-- Ghostty + tmux Kitty graphics lifecycle and transport hardening for 3rd/image.nvim.
-- Loaded lazily from lua/plugins/nvim-image.lua `config()` (0 ms startup impact).
--
-- Fixes seven upstream defects without modifying ~/.local/share/nvim/lazy/image.nvim:
--   1. Replaces foreign-pane `/dev/ttysXXX` clear writes and async `uv_tty_t(fd=1)` writes
--      with serialized `vim.api.nvim_ui_send()` frames through Neovim's TUI client.
--   2. Promotes Neovim's own `$TMUX_PANE` to `allow-passthrough all` asynchronously.
--   3. Namespaces 24-bit Kitty `image_id` values per Neovim PID (`[16385, 16777215]`).
--   4. Upgrades Kitty deletes from lowercase `d=i`/`d=a` to uppercase `d=I`/`d=A` (frees RAM).
--   5. Sweeps ALL invalid/unloaded/off-tab images without early `return`.
--   6. Rejects late async ImageMagick (`magick`) resize callbacks on closed/hidden buffers.
--   7. Hides placements when switching tmux windows while keeping them visible on macOS Cmd+Tab.

local M = {}

local bit = require("bit")
local uv = vim.uv or vim.loop

local did_setup = false
local is_tmux = vim.env.TMUX ~= nil
local tmux_pane = vim.env.TMUX_PANE

-- Compute a non-zero 10-bit instance prefix [1, 1023] from Neovim's OS PID.
-- Upper 10 bits (14..23) = PID tag; lower 14 bits (0..13) = local counter [1, 16383].
local pid = vim.fn.getpid()
local pid_tag = bit.band(bit.bxor(pid, bit.rshift(pid, 5), bit.rshift(pid, 10)), 0x3FF)
if pid_tag == 0 then
	pid_tag = 0x3FF
end
local ID_BASE = bit.lshift(pid_tag, 14)
local ID_MAX_SEQ = 0x3FFF -- 16,383 ids per Neovim instance
local id_seq = 0

local function next_namespaced_id()
	id_seq = (id_seq % ID_MAX_SEQ) + 1
	return ID_BASE + id_seq
end

local function is_namespaced_id(id)
	return type(id) == "number" and id > ID_BASE and id <= (ID_BASE + ID_MAX_SEQ)
end

---@param sequence string
---@return string
local function tmux_escape(sequence)
	return "\x1bPtmux;" .. sequence:gsub("\x1b", "\x1b\x1b") .. "\x1b\\"
end

--- Send raw terminal escape bytes through Neovim's serialized TUI client channel.
--- Safe no-op in headless sessions (`#nvim_list_uis() == 0`) so test stdout stays clean.
---@param data string
---@param escape? boolean
local function ui_write(data, escape)
	if not data or data == "" then
		return
	end
	if #vim.api.nvim_list_uis() == 0 then
		return
	end
	local payload = (escape and is_tmux) and tmux_escape(data) or data
	vim.api.nvim_ui_send(payload)
end

--- Send a Kitty Graphics APC control command (`\x1b_G...\x1b\`).
---@param control string Comma-separated Kitty control payload (e.g. "a=d,d=A,q=2")
local function send_kitty_control(control)
	ui_write("\x1b_G" .. control .. "\x1b\\", true)
end

local function promote_tmux_passthrough()
	if not is_tmux then
		return
	end
	-- Non-blocking: promote active pane + global passthrough and register tmux-level
	-- client_tty cleanup hooks so window/session/zoom/kill transitions wipe stale
	-- placements even when Neovim is unfocused in a sibling split pane.
	if tmux_pane and tmux_pane ~= "" then
		pcall(vim.system, { "tmux", "set", "-p", "-t", tmux_pane, "allow-passthrough", "all" }, { detach = false })
	end
	pcall(vim.system, { "tmux", "set", "-g", "allow-passthrough", "all" }, { detach = false })

	local clear_script = vim.fn.stdpath("config") .. "/utils/tmux/clear-ghostty-images.sh"
	if vim.fn.filereadable(clear_script) == 1 then
		local run_cmd = string.format("run-shell -b %q", clear_script)
		for _, hook in ipairs({
			"session-window-changed",
			"client-session-changed",
			"after-split-window",
			"after-resize-pane",
			"after-kill-pane",
		}) do
			pcall(vim.system, { "tmux", "set-hook", "-g", hook, run_cmd }, { detach = false })
		end
		pcall(vim.system, { "tmux", "set-hook", "-gw", "pane-exited", run_cmd }, { detach = false })
	end
end

local function patch_kitty_helpers()
	local codes = require("image/backends/kitty/codes")
	local helpers = require("image/backends/kitty/helpers")
	local tmux_utils = require("image/utils/tmux")
	package.loaded["image.backends.kitty.helpers"] = helpers

	local function build_control_payload(config)
		local parts = {}
		for k, v in pairs(config) do
			if v ~= nil and k ~= "tty" then
				local key = codes.control.keys[k]
				if key then
					if type(v) == "number" then
						v = string.format("%d", v)
					end
					parts[#parts + 1] = key .. "=" .. tostring(v)
				end
			end
		end
		table.sort(parts) -- deterministic key order for testing and debugging
		return table.concat(parts, ",")
	end

	local function get_chunked(str, chunk_size)
		local sz = (type(chunk_size) == "number" and chunk_size > 0) and chunk_size or 4096
		local chunks = {}
		for i = 1, #str, sz do
			chunks[#chunks + 1] = str:sub(i, i + sz - 1):gsub("%s", "")
		end
		return chunks
	end

	helpers.write = function(data, _ignored_tty, escape)
		ui_write(data, escape)
	end

	helpers.move_cursor = function(x, y, save)
		if save then
			ui_write("\x1b[s", false)
		end
		ui_write(string.format("\x1b[%d;%dH", y, x), false)
	end

	helpers.restore_cursor = function()
		ui_write("\x1b[u", false)
	end

	helpers.update_sync_start = function()
		ui_write("\x1b[?2026h", false)
	end

	helpers.update_sync_end = function()
		ui_write("\x1b[?2026l", false)
	end

	helpers.write_graphics = function(config, data, direct_chunk_size)
		local cfg = vim.tbl_extend("force", {}, config or {})
		cfg.tty = nil -- never write to foreign inactive tmux pane slave PTYs
		if cfg.action == codes.control.action.delete then
			if cfg.display_delete == "i" then
				cfg.display_delete = "I" -- delete placements AND free Ghostty RGBA texture
			elseif cfg.display_delete == "a" then
				cfg.display_delete = "A" -- delete all active-screen placements AND textures
			end
		end

		local control_payload = build_control_payload(cfg)
		if not data then
			ui_write("\x1b_G" .. control_payload .. "\x1b\\", true)
			return
		end

		local payload_bytes = data
		if cfg.transmit_medium == codes.control.transmit_medium.direct then
			local fd = io.open(data, "rb")
			if not fd then
				return
			end
			payload_bytes = fd:read("*a") or ""
			fd:close()
		end

		local encoded = vim.base64.encode(payload_bytes):gsub("%-", "/")
		local chunks = get_chunked(encoded, direct_chunk_size)
		local m = #chunks > 1 and 1 or 0
		local header = control_payload .. ",m=" .. m
		for i = 1, #chunks do
			ui_write("\x1b_G" .. header .. ";" .. chunks[i] .. "\x1b\\", true)
			header = (i == #chunks - 1) and "m=0" or "m=1"
			if #chunks > 1 then
				uv.sleep(1)
			end
		end
	end

	helpers.write_graphics_at = function(config, x, y)
		if is_tmux then
			local pane_pos = tmux_utils.get_pane_position()
			x = x + (pane_pos.left or 0)
			y = y + (pane_pos.top or 0)
		end
		local cfg = vim.tbl_extend("force", {}, config or {})
		cfg.tty = nil
		local seq = string.format(
			"\x1b[?2026h\x1b[s\x1b[%d;%dH\x1b_G%s\x1b\\\x1b[u\x1b[?2026l",
			y,
			x,
			build_control_payload(cfg)
		)
		ui_write(seq, true)
	end
end

local function patch_image_ids_and_backend()
	local image_mod = require("image/image")
	package.loaded["image.image"] = image_mod

	local orig_from_file = image_mod.from_file
	local seeded_mt = false
	image_mod.from_file = function(path, options, state)
		local img = orig_from_file(path, options, state)
		if img then
			if not seeded_mt then
				local mt = getmetatable(img)
				if type(mt) == "table" and type(mt.next_internal_id) == "number" then
					mt.next_internal_id = next_namespaced_id()
					seeded_mt = true
				end
			end
			if not is_namespaced_id(img.internal_id) then
				img.internal_id = next_namespaced_id()
			end
		end
		return img
	end

	local kitty = require("image/backends/kitty")
	package.loaded["image.backends.kitty"] = kitty

	local orig_render = kitty.render
	kitty.render = function(image, x, y, width, height)
		if image and not is_namespaced_id(image.internal_id) then
			image.internal_id = next_namespaced_id()
		end
		return orig_render(image, x, y, width, height)
	end

	local orig_clear = kitty.clear
	kitty.clear = function(image_id, shallow)
		if image_id and kitty.state and kitty.state.images then
			local img = kitty.state.images[image_id]
			local was_rendered = img and img.is_rendered
			local internal_id = img and img.internal_id
			orig_clear(image_id, shallow)
			-- If an image was mid-flight (`is_rendered == false`) when cleared, still force-delete its ID.
			if not was_rendered and internal_id then
				send_kitty_control(string.format("a=d,d=I,i=%d,q=2", internal_id))
			end
			return
		end

		-- Full clear: delete every tracked instance ID first, then purge active screen with `d=A`.
		if kitty.state and kitty.state.images then
			for _, img in pairs(kitty.state.images) do
				if img and img.internal_id then
					send_kitty_control(string.format("a=d,d=I,i=%d,q=2", img.internal_id))
				end
			end
		end
		orig_clear(nil, shallow)
	end
end

---@param img table
---@param tab_wins? table<number, boolean>
---@return boolean
local function is_image_displayable(img, tab_wins)
	if not img then
		return false
	end
	if img.buffer ~= nil then
		if not vim.api.nvim_buf_is_valid(img.buffer) or not vim.api.nvim_buf_is_loaded(img.buffer) then
			return false
		end
		if img.window == nil and #vim.fn.win_findbuf(img.buffer) == 0 then
			return false
		end
	end
	if img.window ~= nil then
		if not vim.api.nvim_win_is_valid(img.window) then
			return false
		end
		if tab_wins and not tab_wins[img.window] then
			return false
		end
		if img.buffer ~= nil and vim.api.nvim_win_get_buf(img.window) ~= img.buffer then
			return false
		end
	end
	return true
end

local function patch_renderer_guard()
	local renderer = require("image/renderer")
	package.loaded["image.renderer"] = renderer

	local orig_renderer_render = renderer.render
	renderer.render = function(image)
		local tab_wins = {}
		for _, w in ipairs(vim.api.nvim_tabpage_list_wins(0)) do
			tab_wins[w] = true
		end
		if not is_image_displayable(image, tab_wins) then
			if image then
				image.pending_transform_key = nil
				if image.internal_id then
					send_kitty_control(string.format("a=d,d=I,i=%d,q=2", image.internal_id))
				end
			end
			return false
		end
		return orig_renderer_render(image)
	end
end

--- Sweep ALL non-displayable images without early return (fixes image.nvim init.lua:307-331).
function M.sweep_invalid_images()
	local ok, api = pcall(require, "image")
	if not ok or not api then
		return
	end
	local tab_wins = {}
	for _, w in ipairs(vim.api.nvim_tabpage_list_wins(0)) do
		tab_wins[w] = true
	end
	for _, img in ipairs(api.get_images()) do
		if not is_image_displayable(img, tab_wins) then
			img.pending_transform_key = nil
			pcall(function()
				img:clear()
			end)
		end
	end
end

---@param bufnr number
---@param winid? number
local function clear_buffer_images(bufnr, winid)
	local ok, api = pcall(require, "image")
	if not ok or not api then
		return
	end
	local query = winid and { buffer = bufnr, window = winid } or { buffer = bufnr }
	for _, img in ipairs(api.get_images(query)) do
		img.pending_transform_key = nil
		pcall(function()
			img:clear()
		end)
	end
end

--- Purge all tracked images and force Ghostty to clear active-screen Kitty textures (`d=A`).
function M.clear_all()
	local ok, api = pcall(require, "image")
	if ok and api then
		for _, img in ipairs(api.get_images()) do
			img.pending_transform_key = nil
			pcall(function()
				img:clear()
			end)
		end
		pcall(api.clear)
	end
	send_kitty_control("a=d,d=A,q=2")
end

local function setup_lifecycle_autocmds()
	local group = vim.api.nvim_create_augroup("UserImageGhosttyCleanup", { clear = true })

	-- Synchronous + deferred clear when a buffer leaves a window (`:bd`, `<leader>bh`, `:close`, `:e`).
	vim.api.nvim_create_autocmd("BufWinLeave", {
		group = group,
		callback = function(args)
			local winid = vim.fn.bufwinid(args.buf)
			clear_buffer_images(args.buf, (winid and winid ~= -1) and winid or nil)
			vim.schedule(M.sweep_invalid_images)
		end,
	})

	-- Catch background buffer deletions (`<leader>bo`, `:%bd`, `:bwipeout`, unloaded buffers).
	vim.api.nvim_create_autocmd({ "BufHidden", "BufUnload", "BufDelete", "BufWipeout" }, {
		group = group,
		callback = function(args)
			clear_buffer_images(args.buf, nil)
			vim.schedule(function()
				clear_buffer_images(args.buf, nil)
				M.sweep_invalid_images()
			end)
		end,
	})

	-- Full-loop replacement for image.nvim's early-return `{ BufLeave, WinClosed, TabEnter }` handler.
	vim.api.nvim_create_autocmd({ "BufLeave", "WinClosed", "TabEnter" }, {
		group = group,
		callback = function()
			vim.schedule(M.sweep_invalid_images)
		end,
	})

	-- Smart tmux visibility: hide when Neovim's tmux window becomes inactive, session detaches,
	-- or a sibling pane zooms full-screen over Neovim; always refresh placements on FocusGained
	-- in case tmux client_tty hooks cleared visible placements while Neovim was in a split pane.
	local focus_seq = 0

	vim.api.nvim_create_autocmd("FocusLost", {
		group = group,
		callback = function()
			if not is_tmux or not tmux_pane or tmux_pane == "" then
				return
			end
			focus_seq = focus_seq + 1
			local seq = focus_seq
			vim.system(
				{
					"tmux",
					"display-message",
					"-p",
					"-t",
					tmux_pane,
					"#{window_active} #{session_attached} #{window_zoomed_flag} #{pane_active}",
				},
				{ text = true },
				vim.schedule_wrap(function(res)
					if seq ~= focus_seq or res.code ~= 0 then
						return
					end
					local win_active, sess_attached, win_zoomed, pane_active =
						(res.stdout or ""):match("^(%d+)%s+(%d+)%s+(%d+)%s+(%d+)")
					local hidden_by_zoom = (win_zoomed == "1" and pane_active == "0")
					if win_active == "0" or sess_attached == "0" or hidden_by_zoom then
						local ok, api = pcall(require, "image")
						if not ok or not api then
							return
						end
						for _, img in ipairs(api.get_images()) do
							if img.is_rendered then
								pcall(function()
									img:clear(true)
								end)
							end
						end
					end
				end)
			)
		end,
	})

	vim.api.nvim_create_autocmd("FocusGained", {
		group = group,
		callback = function()
			focus_seq = focus_seq + 1
			if not is_tmux then
				return
			end
			vim.schedule(function()
				M.sweep_invalid_images()
				local ok, api = pcall(require, "image")
				if not ok or not api then
					return
				end
				local imgs = api.get_images()
				if #imgs == 0 then
					return
				end
				local tab_wins = {}
				for _, w in ipairs(vim.api.nvim_tabpage_list_wins(0)) do
					tab_wins[w] = true
				end
				for _, img in ipairs(imgs) do
					if is_image_displayable(img, tab_wins) then
						pcall(function()
							img:clear(true)
							img:render()
						end)
					end
				end
			end)
		end,
	})

	-- Synchronous exit teardown BEFORE TUI client detaches or sends `\x1b[?1049l`.
	vim.api.nvim_create_autocmd({ "ExitPre", "VimLeavePre" }, {
		group = group,
		callback = function()
			M.clear_all()
		end,
	})

	vim.api.nvim_create_user_command("ImageClear", function()
		M.clear_all()
	end, { desc = "Clear all terminal Kitty graphics placements and Ghostty image cache" })
end

function M.setup()
	if did_setup then
		return
	end
	did_setup = true

	promote_tmux_passthrough()
	patch_kitty_helpers()
	patch_image_ids_and_backend()
	patch_renderer_guard()
	setup_lifecycle_autocmds()
end

return M
