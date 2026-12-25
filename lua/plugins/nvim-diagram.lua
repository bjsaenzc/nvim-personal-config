-- diagram.nvim keys its renderer caches only by source text. Without this
-- discriminator, an image rendered before a renderer-option change is reused
-- indefinitely, so changes to scale/padding/theme appear to do nothing. The hash
-- is appended to the source as a comment in the diagram's own language.
local function key_cache_by_options(renderer_id, comment)
	-- diagram.nvim's integrations require renderers by slash path, which Lua
	-- caches separately from the dotted name, so each spelling would otherwise
	-- be a distinct module instance. Patch the instance diagram.nvim uses and
	-- alias the dotted name to it so all diagram actions share the same wrapper.
	local renderer = require("diagram/renderers/" .. renderer_id)
	package.loaded["diagram.renderers." .. renderer_id] = renderer
	local render = renderer.render
	renderer.render = function(source, renderer_opts)
		-- Copied because the D2 renderer writes its default format back into the
		-- table, which would change the hash between the first and second render.
		renderer_opts = vim.deepcopy(renderer_opts or {})
		local options_hash = vim.fn.sha256(vim.inspect(renderer_opts))
		return render(source .. "\n" .. comment .. " diagram-render-options: " .. options_hash, renderer_opts)
	end
end

-- All Mermaid 12 diagram schemas that default to useMaxWidth = true. Disabling
-- useMaxWidth makes Mermaid emit explicit natural pixel width/height attributes
-- instead of width="100%", avoiding forced SVG upscaling on small diagrams and
-- 800 px headless viewport shrinking on wide diagrams.
local MERMAID_MAX_WIDTH_SCHEMAS = {
	"agentflow",
	"architecture",
	"block",
	"c4",
	"class",
	"cynefin",
	"er",
	"eventmodeling",
	"flowchart",
	"gantt",
	"gitGraph",
	"ishikawa",
	"journey",
	"kanban",
	"mindmap",
	"packet",
	"pie",
	"quadrantChart",
	"radar",
	"requirement",
	"sankey",
	"sequence",
	"state",
	"swimlane",
	"timeline",
	"treeView",
	"usecase",
	"venn",
	"xyChart",
}

local function get_diagram_cache_dir()
	return vim.fn.stdpath("cache") .. "/diagram-cache"
end

local function get_viewport_cache_dir()
	local dir = get_diagram_cache_dir() .. "/viewports"
	vim.fn.mkdir(dir, "p")
	return dir
end

local function ensure_mermaid_natural_config()
	local parts = {}
	for _, schema in ipairs(MERMAID_MAX_WIDTH_SCHEMAS) do
		parts[#parts + 1] = string.format('%q:{"useMaxWidth":false}', schema)
	end
	local json = "{" .. table.concat(parts, ",") .. "}"
	local hash8 = vim.fn.sha256(json):sub(1, 8)
	local cache_dir = get_diagram_cache_dir()
	vim.fn.mkdir(cache_dir, "p")
	local cfg_path = cache_dir .. "/mermaid-natural-" .. hash8 .. ".json"
	if vim.fn.filereadable(cfg_path) == 0 then
		vim.fn.writefile({ json }, cfg_path)
	end
	return cfg_path
end

-- High-quality, light-themed PNG settings for <leader>KO, keyed by renderer id.
local viewer_options = {
	mermaid = {
		background = "transparent",
		theme = "neutral",
		scale = 4,
	},
	d2 = {
		theme_id = 0, -- Neutral Default
		scale = 2, -- on top of D2's built-in 2x PNG device scale
		cli_args = { "--pad", "32" },
	},
}

local renderer_labels = {
	mermaid = "Mermaid",
	d2 = "D2",
	plantuml = "PlantUML",
	gnuplot = "Gnuplot",
}

local HEADER_ROWS = 2
local MAX_ZOOM = 8.0
local ZOOM_STEP = 1.25

-- Active interactive viewer sessions keyed by window handle (sessions[win] = session).
local sessions = {}
local render_seq = 0
local configured_renderer_options = {}

local function stop_and_close_timer(timer)
	if not timer then
		return
	end
	if timer:is_active() then
		timer:stop()
	end
	if not timer:is_closing() then
		timer:close()
	end
end

local function unlink_file(path)
	if path and path ~= "" then
		pcall((vim.uv or vim.loop).fs_unlink, path)
	end
end

local function expand_fence_range(bufnr, ft, start_row, end_row)
	local lines = vim.api.nvim_buf_get_lines(bufnr, 0, -1, false)
	if ft == "markdown" then
		for i = start_row, 0, -1 do
			local line = lines[i + 1]
			if line and (line:match("^[%s>]*```+") or line:match("^[%s>]*~~~+")) then
				start_row = i
				break
			end
		end
		for i = math.max(end_row, start_row + 1), #lines - 1 do
			local line = lines[i + 1]
			if line and (line:match("^[%s>]*```+%s*$") or line:match("^[%s>]*~~~+%s*$")) then
				end_row = i
				break
			end
		end
	elseif ft == "norg" then
		local next_line = lines[end_row + 2]
		if next_line and next_line:match("^%s*@end%s*$") then
			end_row = end_row + 1
		end
	end
	return start_row, end_row
end

local function find_diagram_at_cursor(bufnr)
	bufnr = (not bufnr or bufnr == 0) and vim.api.nvim_get_current_buf() or bufnr
	local ft = vim.bo[bufnr].filetype
	local integrations_mod = require("diagram/integrations")
	local integration
	for _, candidate_integ in ipairs({ integrations_mod.markdown, integrations_mod.neorg }) do
		if candidate_integ and vim.tbl_contains(candidate_integ.filetypes, ft) then
			integration = candidate_integ
			break
		end
	end
	if not integration then
		return nil, nil
	end

	local row = vim.api.nvim_win_get_cursor(0)[1] - 1
	local diagrams = integration.query_buffer_diagrams(bufnr)
	for _, candidate in ipairs(diagrams) do
		local s_row, e_row = expand_fence_range(bufnr, ft, candidate.range.start_row, candidate.range.end_row)
		if row >= s_row and row <= e_row then
			return candidate, integration
		end
	end
	return nil, integration
end

local function render_diagram_async(renderer, source, renderer_opts, label, on_ready)
	local result = renderer.render(source, renderer_opts)
	if not result then
		return
	end

	local finish = function()
		if vim.fn.filereadable(result.file_path) == 1 then
			on_ready(result.file_path)
		else
			vim.notify(label .. " PNG was not created", vim.log.levels.ERROR)
		end
	end

	if not result.job_id then
		vim.schedule(finish)
		return
	end

	vim.notify("Rendering " .. label .. " diagram...", vim.log.levels.INFO, { timeout = 3000 })

	local tries = 0
	local max_tries = 300 -- 30 seconds at 100 ms interval
	local timer = (vim.uv or vim.loop).new_timer()
	if not timer then
		return
	end

	timer:start(
		0,
		100,
		vim.schedule_wrap(function()
			tries = tries + 1
			if vim.fn.jobwait({ result.job_id }, 0)[1] == -1 then
				if tries >= max_tries then
					stop_and_close_timer(timer)
					vim.notify("Timed out waiting for " .. label .. " PNG render", vim.log.levels.WARN)
				end
				return
			end
			stop_and_close_timer(timer)
			finish()
		end)
	)
end

local function read_png_dimensions(path)
	local ok_dim, dim_mod = pcall(require, "image/utils/dimensions")
	if ok_dim and dim_mod and type(dim_mod.get_dimensions) == "function" then
		local dims = dim_mod.get_dimensions(path)
		if dims and dims.width and dims.height and dims.width > 0 and dims.height > 0 then
			return dims
		end
	end
	local ok_proc, proc_mod = pcall(require, "image/processors/magick_cli")
	if ok_proc and proc_mod and type(proc_mod.get_dimensions) == "function" then
		local ok_call, dims = pcall(proc_mod.get_dimensions, path)
		if ok_call and dims and dims.width and dims.height and dims.width > 0 and dims.height > 0 then
			return dims
		end
	end
	return nil
end

local function get_cell_pixels()
	local ok_term, term_mod = pcall(require, "image/utils/term")
	if ok_term and term_mod and type(term_mod.get_size) == "function" then
		local sz = term_mod.get_size()
		if
			sz
			and type(sz.cell_width) == "number"
			and sz.cell_width > 0
			and type(sz.cell_height) == "number"
			and sz.cell_height > 0
		then
			return sz.cell_width, sz.cell_height
		end
	end
	return 10, 20
end

local function compute_avail_area(win)
	local cell_w, cell_h = get_cell_pixels()
	local win_cols = vim.api.nvim_win_get_width(win)
	local win_rows = vim.api.nvim_win_get_height(win)
	-- Leave 1 right column and 1 bottom row as margin for image.nvim's math.ceil
	-- aspect-ratio adjustment so placements never clip against split borders.
	local avail_cols = math.max(10, win_cols - 1)
	local avail_rows = math.max(4, win_rows - HEADER_ROWS - 1)
	return avail_cols, avail_rows, avail_cols * cell_w, avail_rows * cell_h, cell_w, cell_h, win_cols, win_rows
end

local function cancel_pending_crop(session)
	if session.pending_crop_job then
		local job = session.pending_crop_job
		session.pending_crop_job = nil
		pcall(function()
			job:kill(15)
		end)
	end
	if session.pending_crop_path then
		unlink_file(session.pending_crop_path)
		session.pending_crop_path = nil
	end
end

local function cleanup_session(win)
	local session = sessions[win]
	if not session then
		return
	end
	sessions[win] = nil
	stop_and_close_timer(session.resize_timer)
	session.resize_timer = nil
	cancel_pending_crop(session)
	if session.image then
		pcall(function()
			session.image:clear()
		end)
		session.image = nil
	end
	unlink_file(session.crop_path)
	session.crop_path = nil
end

local function update_session_header(session, needs_crop)
	if not vim.api.nvim_buf_is_valid(session.buf) then
		return
	end
	local pan_info = ""
	if needs_crop then
		pan_info = string.format(
			"  |  Pan: x=%d/%d y=%d/%d",
			session.pan_x,
			session.max_pan_x,
			session.pan_y,
			session.max_pan_y
		)
	end
	local line1 = string.format(
		" %s Diagram  |  Zoom: %d%% (%s)  |  Source: %dx%d px%s",
		session.label,
		math.floor(session.zoom * 100 + 0.5),
		session.mode,
		session.src_w,
		session.src_h,
		pan_info
	)
	local line2 = " [+/=] zoom in  [-] zoom out  [0] fit  [1] 100%  [F] fill  [hjkl/HJKL] pan  [o] open  [q] close"
	vim.bo[session.buf].modifiable = true
	vim.api.nvim_buf_set_lines(session.buf, 0, -1, false, { line1, line2, "" })
	vim.bo[session.buf].modifiable = false
end

local function display_image_in_session(session, file_path, disp_cols, disp_rows, is_crop)
	if sessions[session.win] ~= session then
		if is_crop then
			unlink_file(file_path)
		end
		return
	end
	if
		not vim.api.nvim_win_is_valid(session.win)
		or not vim.api.nvim_buf_is_valid(session.buf)
		or vim.api.nvim_win_get_buf(session.win) ~= session.buf
	then
		if is_crop then
			unlink_file(file_path)
		end
		return
	end

	local prev_image = session.image
	local prev_crop = session.crop_path
	session.image = nil
	session.crop_path = is_crop and file_path or nil

	if prev_image then
		pcall(function()
			prev_image:clear()
		end)
	end
	if prev_crop and prev_crop ~= file_path then
		unlink_file(prev_crop)
	end

	update_session_header(session, is_crop)

	-- Do not transmit Kitty placements while the viewer window lives in a
	-- background tab; TabEnter re-renders it when the tab becomes active.
	if vim.api.nvim_win_get_tabpage(session.win) ~= vim.api.nvim_get_current_tabpage() then
		return
	end

	render_seq = render_seq + 1
	local img_id = string.format("diagram-viewer:%d:%d", session.win, render_seq)
	local ok_img, image_nvim = pcall(require, "image")
	if not ok_img or not image_nvim then
		return
	end

	local ok_from, img = pcall(image_nvim.from_file, file_path, {
		id = img_id,
		window = session.win,
		buffer = session.buf,
		x = 0,
		y = HEADER_ROWS,
		inline = true,
		with_virtual_padding = true,
	})
	if not ok_from or not img then
		return
	end

	-- Bypass image.nvim's global 90% clamps and cloning quirk; explicit width
	-- and height passed to render() also bypass global scale_factor = 1.75.
	img.ignore_global_max_size = true
	session.image = img
	pcall(function()
		img:render({ width = disp_cols, height = disp_rows })
	end)
end

local function render_session_viewport(session)
	if sessions[session.win] ~= session then
		return
	end
	if
		not vim.api.nvim_win_is_valid(session.win)
		or not vim.api.nvim_buf_is_valid(session.buf)
		or vim.api.nvim_win_get_buf(session.win) ~= session.buf
	then
		cleanup_session(session.win)
		return
	end

	local avail_cols, avail_rows, avail_px_w, avail_px_h, cell_w, cell_h, win_cols, win_rows =
		compute_avail_area(session.win)
	session.last_win_cols = win_cols
	session.last_win_rows = win_rows

	local fit_scale = math.min(avail_px_w / session.src_w, avail_px_h / session.src_h)
	local min_zoom = math.max(0.05, math.min(0.25, fit_scale * 0.5))
	session.fit_scale = fit_scale
	session.min_zoom = min_zoom

	if session.mode == "fit" then
		session.zoom = math.min(1.0, fit_scale)
		session.pan_x = 0
		session.pan_y = 0
	elseif session.mode == "fill" then
		session.zoom = math.min(MAX_ZOOM, fit_scale)
		session.pan_x = 0
		session.pan_y = 0
	else
		session.zoom = math.max(min_zoom, math.min(MAX_ZOOM, session.zoom))
	end

	local zoom = session.zoom
	local visible_src_w = math.max(1, math.min(session.src_w, math.floor(avail_px_w / zoom)))
	local visible_src_h = math.max(1, math.min(session.src_h, math.floor(avail_px_h / zoom)))
	local max_pan_x = math.max(0, session.src_w - visible_src_w)
	local max_pan_y = math.max(0, session.src_h - visible_src_h)

	session.visible_src_w = visible_src_w
	session.visible_src_h = visible_src_h
	session.max_pan_x = max_pan_x
	session.max_pan_y = max_pan_y
	session.pan_x = math.max(0, math.min(math.floor(session.pan_x + 0.5), max_pan_x))
	session.pan_y = math.max(0, math.min(math.floor(session.pan_y + 0.5), max_pan_y))

	local disp_cols = math.max(1, math.min(avail_cols, math.floor((visible_src_w * zoom) / cell_w + 0.5)))
	local disp_rows = math.max(1, math.min(avail_rows, math.floor((visible_src_h * zoom) / cell_h + 0.5)))
	local needs_crop = (visible_src_w < session.src_w) or (visible_src_h < session.src_h)

	session.req_seq = session.req_seq + 1
	local seq = session.req_seq
	cancel_pending_crop(session)

	if not needs_crop then
		display_image_in_session(session, session.source_path, disp_cols, disp_rows, false)
		return
	end

	local crop_path = string.format("%s/vp-%d-%d-%d.png", get_viewport_cache_dir(), vim.fn.getpid(), session.win, seq)
	session.pending_crop_path = crop_path

	session.pending_crop_job = vim.system(
		{
			"magick",
			session.source_path,
			"-crop",
			string.format("%dx%d+%d+%d", visible_src_w, visible_src_h, session.pan_x, session.pan_y),
			"+repage",
			"png:" .. crop_path,
		},
		{},
		vim.schedule_wrap(function(res)
			if session.pending_crop_path == crop_path then
				session.pending_crop_path = nil
				session.pending_crop_job = nil
			end
			if sessions[session.win] ~= session or session.req_seq ~= seq then
				unlink_file(crop_path)
				return
			end
			if res.code ~= 0 or vim.fn.filereadable(crop_path) ~= 1 then
				unlink_file(crop_path)
				vim.notify("Diagram viewport crop failed", vim.log.levels.ERROR)
				return
			end
			display_image_in_session(session, crop_path, disp_cols, disp_rows, true)
		end)
	)
end

local function set_session_zoom(session, new_zoom, new_mode)
	local _, _, avail_px_w, avail_px_h = compute_avail_area(session.win)
	local fit_scale = math.min(avail_px_w / session.src_w, avail_px_h / session.src_h)
	local min_zoom = math.max(0.05, math.min(0.25, fit_scale * 0.5))
	local clamped = math.max(min_zoom, math.min(MAX_ZOOM, new_zoom))

	local vis_w = session.visible_src_w or session.src_w
	local vis_h = session.visible_src_h or session.src_h
	local center_x = session.pan_x + (vis_w / 2)
	local center_y = session.pan_y + (vis_h / 2)

	local new_vis_w = math.min(session.src_w, avail_px_w / clamped)
	local new_vis_h = math.min(session.src_h, avail_px_h / clamped)

	session.mode = new_mode or "manual"
	session.zoom = clamped
	session.pan_x = math.floor(center_x - (new_vis_w / 2) + 0.5)
	session.pan_y = math.floor(center_y - (new_vis_h / 2) + 0.5)
	render_session_viewport(session)
end

local function pan_session(session, dx_ratio, dy_ratio)
	local vis_w = session.visible_src_w or session.src_w
	local vis_h = session.visible_src_h or session.src_h
	if dx_ratio ~= 0 then
		local step_x = math.max(1, math.floor(vis_w * math.abs(dx_ratio) + 0.5))
		session.pan_x = session.pan_x + (dx_ratio > 0 and step_x or -step_x)
	end
	if dy_ratio ~= 0 then
		local step_y = math.max(1, math.floor(vis_h * math.abs(dy_ratio) + 0.5))
		session.pan_y = session.pan_y + (dy_ratio > 0 and step_y or -step_y)
	end
	render_session_viewport(session)
end

local function count_normal_wins_in_tab(tabpage)
	local count = 0
	for _, w in ipairs(vim.api.nvim_tabpage_list_wins(tabpage or 0)) do
		if vim.api.nvim_win_is_valid(w) and vim.api.nvim_win_get_config(w).relative == "" then
			count = count + 1
		end
	end
	return count
end

local function close_viewer_session(session)
	local win = session.win
	local layout = session.layout
	local source_win = session.source_win
	local source_tab = session.source_tab

	cleanup_session(win)

	if not vim.api.nvim_win_is_valid(win) then
		return
	end

	if layout == "vsplit" then
		if count_normal_wins_in_tab(0) > 1 then
			pcall(vim.api.nvim_win_close, win, true)
			if source_win and vim.api.nvim_win_is_valid(source_win) then
				pcall(vim.api.nvim_set_current_win, source_win)
			end
		elseif vim.fn.tabpagenr("$") > 1 then
			vim.cmd("tabclose")
		else
			vim.cmd("enew")
		end
	else
		if vim.fn.tabpagenr("$") > 1 then
			vim.cmd("tabclose")
			if source_tab and vim.api.nvim_tabpage_is_valid(source_tab) then
				pcall(vim.api.nvim_set_current_tabpage, source_tab)
			end
			if source_win and vim.api.nvim_win_is_valid(source_win) then
				pcall(vim.api.nvim_set_current_win, source_win)
			end
		else
			vim.cmd("enew")
		end
	end
end

local function attach_viewer_keymaps(session)
	local buf = session.buf
	local map = function(lhs, rhs, desc)
		vim.keymap.set("n", lhs, rhs, { buffer = buf, silent = true, nowait = true, desc = desc })
	end

	map("+", function()
		set_session_zoom(session, session.zoom * ZOOM_STEP, "manual")
	end, "Diagram: Zoom in")
	map("=", function()
		set_session_zoom(session, session.zoom * ZOOM_STEP, "manual")
	end, "Diagram: Zoom in")
	map("-", function()
		set_session_zoom(session, session.zoom / ZOOM_STEP, "manual")
	end, "Diagram: Zoom out")
	map("0", function()
		session.mode = "fit"
		session.pan_x = 0
		session.pan_y = 0
		render_session_viewport(session)
	end, "Diagram: Smart fit")
	map("1", function()
		set_session_zoom(session, 1.0, "manual")
	end, "Diagram: 100% native size")
	map("F", function()
		session.mode = "fill"
		session.pan_x = 0
		session.pan_y = 0
		render_session_viewport(session)
	end, "Diagram: Expand to fill window")

	map("h", function()
		pan_session(session, -0.20, 0)
	end, "Diagram: Pan left")
	map("<Left>", function()
		pan_session(session, -0.20, 0)
	end, "Diagram: Pan left")
	map("l", function()
		pan_session(session, 0.20, 0)
	end, "Diagram: Pan right")
	map("<Right>", function()
		pan_session(session, 0.20, 0)
	end, "Diagram: Pan right")
	map("k", function()
		pan_session(session, 0, -0.20)
	end, "Diagram: Pan up")
	map("<Up>", function()
		pan_session(session, 0, -0.20)
	end, "Diagram: Pan up")
	map("j", function()
		pan_session(session, 0, 0.20)
	end, "Diagram: Pan down")
	map("<Down>", function()
		pan_session(session, 0, 0.20)
	end, "Diagram: Pan down")

	map("H", function()
		pan_session(session, -0.50, 0)
	end, "Diagram: Fast pan left")
	map("L", function()
		pan_session(session, 0.50, 0)
	end, "Diagram: Fast pan right")
	map("K", function()
		pan_session(session, 0, -0.50)
	end, "Diagram: Fast pan up")
	map("J", function()
		pan_session(session, 0, 0.50)
	end, "Diagram: Fast pan down")

	map("^", function()
		session.pan_x = 0
		render_session_viewport(session)
	end, "Diagram: Jump to left edge")
	map("$", function()
		session.pan_x = session.max_pan_x or 0
		render_session_viewport(session)
	end, "Diagram: Jump to right edge")
	map("gg", function()
		session.pan_y = 0
		render_session_viewport(session)
	end, "Diagram: Jump to top edge")
	map("G", function()
		session.pan_y = session.max_pan_y or 0
		render_session_viewport(session)
	end, "Diagram: Jump to bottom edge")

	map("r", function()
		render_session_viewport(session)
	end, "Diagram: Refresh viewport")
	map("o", function()
		vim.ui.open(session.source_path)
	end, "Diagram: Open PNG in system viewer")
	map("q", function()
		close_viewer_session(session)
	end, "Diagram: Close viewer")
	map("<Esc>", function()
		close_viewer_session(session)
	end, "Diagram: Close viewer")
end

local function configure_viewer_window_and_buffer(win, buf, renderer_id)
	pcall(vim.api.nvim_buf_set_name, buf, string.format("diagram://%s/%d/%d", renderer_id, win, buf))
	vim.bo[buf].buftype = "nofile"
	vim.bo[buf].bufhidden = "wipe"
	vim.bo[buf].buflisted = false
	vim.bo[buf].swapfile = false
	vim.bo[buf].modifiable = false
	vim.bo[buf].filetype = "diagram_viewer"

	-- Scoped strictly to vim.wo[win] so adjacent Markdown splits keep their gutters and winbar.
	vim.wo[win].number = false
	vim.wo[win].relativenumber = false
	vim.wo[win].signcolumn = "no"
	vim.wo[win].foldcolumn = "0"
	vim.wo[win].cursorline = false
	vim.wo[win].wrap = false
	vim.wo[win].spell = false
	vim.wo[win].list = false
	vim.wo[win].colorcolumn = ""
	vim.wo[win].winbar = ""
end

local function open_viewer_window(layout, source_win, source_tab, renderer_id)
	if layout == "tab" then
		vim.cmd("tabnew")
		local win = vim.api.nvim_get_current_win()
		local buf = vim.api.nvim_get_current_buf()
		configure_viewer_window_and_buffer(win, buf, renderer_id)
		return win, buf
	end

	-- Vertical split mode: return to source tab/window if still valid, and reuse
	-- an existing diagram vertical split in that tab when present.
	if source_tab and vim.api.nvim_tabpage_is_valid(source_tab) then
		pcall(vim.api.nvim_set_current_tabpage, source_tab)
	end

	local existing_win
	for _, w in ipairs(vim.api.nvim_tabpage_list_wins(0)) do
		if sessions[w] and sessions[w].layout == "vsplit" and vim.api.nvim_win_is_valid(w) then
			existing_win = w
			break
		end
	end

	local win
	if existing_win then
		cleanup_session(existing_win)
		win = existing_win
		vim.api.nvim_set_current_win(win)
	else
		if source_win and vim.api.nvim_win_is_valid(source_win) then
			pcall(vim.api.nvim_set_current_win, source_win)
		end
		vim.cmd("vsplit")
		win = vim.api.nvim_get_current_win()
	end

	local buf = vim.api.nvim_create_buf(false, true)
	vim.api.nvim_win_set_buf(win, buf)
	configure_viewer_window_and_buffer(win, buf, renderer_id)
	return win, buf
end

local function open_diagram_viewer(layout)
	local source_win = vim.api.nvim_get_current_win()
	local source_tab = vim.api.nvim_get_current_tabpage()
	local diagram, integration = find_diagram_at_cursor(0)
	if not diagram or not integration then
		vim.notify("No diagram found at cursor", vim.log.levels.INFO)
		return
	end

	local renderer
	for _, r in ipairs(integration.renderers) do
		if r.id == diagram.renderer_id then
			renderer = r
			break
		end
	end
	if not renderer then
		vim.notify("No renderer found for " .. diagram.renderer_id, vim.log.levels.ERROR)
		return
	end

	local renderer_id = diagram.renderer_id
	local label = renderer_labels[renderer_id] or renderer_id:upper()
	local opts_for_renderer = configured_renderer_options[renderer_id] or {}

	render_diagram_async(renderer, diagram.source, opts_for_renderer, label, function(file_path)
		local dims = read_png_dimensions(file_path)
		if not dims then
			vim.notify("Could not read PNG dimensions: " .. file_path, vim.log.levels.ERROR)
			return
		end

		local win, buf = open_viewer_window(layout, source_win, source_tab, renderer_id)
		local session = {
			win = win,
			buf = buf,
			layout = layout,
			source_win = source_win,
			source_tab = source_tab,
			renderer_id = renderer_id,
			label = label,
			source_path = file_path,
			src_w = dims.width,
			src_h = dims.height,
			mode = "fit",
			zoom = 1.0,
			fit_scale = 1.0,
			min_zoom = 0.1,
			pan_x = 0,
			pan_y = 0,
			visible_src_w = dims.width,
			visible_src_h = dims.height,
			max_pan_x = 0,
			max_pan_y = 0,
			req_seq = 0,
			image = nil,
			crop_path = nil,
			pending_crop_path = nil,
			pending_crop_job = nil,
			resize_timer = nil,
			last_win_cols = nil,
			last_win_rows = nil,
		}
		sessions[win] = session
		attach_viewer_keymaps(session)
		render_session_viewport(session)
	end)
end

local function setup_lifecycle_autocmds()
	local group = vim.api.nvim_create_augroup("UserDiagramViewer", { clear = true })

	vim.api.nvim_create_autocmd("TabEnter", {
		group = group,
		callback = function()
			vim.schedule(function()
				for _, w in ipairs(vim.api.nvim_tabpage_list_wins(0)) do
					local session = sessions[w]
					if session then
						render_session_viewport(session)
					end
				end
			end)
		end,
	})

	vim.api.nvim_create_autocmd("WinResized", {
		group = group,
		callback = function()
			local resized = (vim.v.event and vim.v.event.windows) or vim.tbl_keys(sessions)
			for _, w in ipairs(resized) do
				local session = sessions[w]
				if session and vim.api.nvim_win_is_valid(w) then
					local cols = vim.api.nvim_win_get_width(w)
					local rows = vim.api.nvim_win_get_height(w)
					if cols ~= session.last_win_cols or rows ~= session.last_win_rows then
						stop_and_close_timer(session.resize_timer)
						local timer = (vim.uv or vim.loop).new_timer()
						session.resize_timer = timer
						if timer then
							timer:start(
								40,
								0,
								vim.schedule_wrap(function()
									stop_and_close_timer(timer)
									if session.resize_timer == timer then
										session.resize_timer = nil
									end
									if sessions[w] == session then
										render_session_viewport(session)
									end
								end)
							)
						end
					end
				end
			end
		end,
	})

	vim.api.nvim_create_autocmd("WinClosed", {
		group = group,
		callback = function(args)
			local win = tonumber(args.match)
			if win and sessions[win] then
				cleanup_session(win)
			end
		end,
	})

	vim.api.nvim_create_autocmd("BufWipeout", {
		group = group,
		callback = function(args)
			for win, session in pairs(sessions) do
				if session.buf == args.buf then
					cleanup_session(win)
				end
			end
		end,
	})

	vim.api.nvim_create_autocmd("VimLeavePre", {
		group = group,
		callback = function()
			for win in pairs(sessions) do
				cleanup_session(win)
			end
			local pattern = string.format("%s/vp-%d-*.png", get_diagram_cache_dir() .. "/viewports", vim.fn.getpid())
			for _, f in ipairs(vim.fn.glob(pattern, false, true)) do
				unlink_file(f)
			end
		end,
	})
end

return {
	"3rd/diagram.nvim",
	ft = { "markdown", "norg" },
	dependencies = {
		{
			"3rd/image.nvim",
		},
	},
	config = function(_, opts)
		local mermaid_cfg = vim.fn.shellescape(ensure_mermaid_natural_config())
		opts.renderer_options.mermaid.cli_args = { "-c", mermaid_cfg }
		viewer_options.mermaid.cli_args = { "-c", mermaid_cfg }

		key_cache_by_options("mermaid", "%%")
		key_cache_by_options("d2", "#")

		require("diagram").setup(opts)
		configured_renderer_options = opts.renderer_options or {}
		setup_lifecycle_autocmds()
	end,
	opts = {
		events = {
			render_buffer = {},
			clear_buffer = { "BufLeave" },
		},
		renderer_options = {
			mermaid = {
				background = "transparent",
				theme = "dark",
				scale = 2,
			},
			d2 = {
				theme_id = 200, -- Dark Mauve
				-- D2 already exports PNGs at a 2x device scale, so 1 here is the
				-- counterpart of Mermaid's scale = 2. dark_theme_id is SVG-only.
				scale = 1,
				cli_args = { "--pad", "32" },
			},
		},
	},
	keys = {
		{
			"<leader>KK",
			function()
				open_diagram_viewer("tab")
			end,
			mode = "n",
			ft = { "markdown", "norg" },
			desc = "Show diagram in new tab",
		},
		{
			"<leader>KV",
			function()
				open_diagram_viewer("vsplit")
			end,
			mode = "n",
			ft = { "markdown", "norg" },
			desc = "Show diagram in vertical split",
		},
		{
			"<leader>KO",
			function()
				local diagram = find_diagram_at_cursor(0)
				if not diagram or not viewer_options[diagram.renderer_id] then
					vim.notify("No Mermaid or D2 diagram found at cursor", vim.log.levels.INFO)
					return
				end

				local renderer_id = diagram.renderer_id
				local label = "High-quality " .. (renderer_labels[renderer_id] or renderer_id)
				local renderer = require("diagram/renderers/" .. renderer_id)
				render_diagram_async(renderer, diagram.source, viewer_options[renderer_id], label, function(file_path)
					vim.ui.open(file_path)
				end)
			end,
			mode = "n",
			ft = { "markdown", "norg" },
			desc = "Open Mermaid/D2 PNG in system viewer",
		},
	},
}
