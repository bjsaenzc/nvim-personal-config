-- floatterm.nvim
-- A toggleable floating terminal window for Neovim

local M = {}

-- —— Defaults ——

M.defaults = {
	width = 0.8,
	height = 0.8,
	border = "rounded",
	title = "Terminal",
	keymap = "<leader>te",
	term_keymap = "<M-t>",
}

M.config = {}

-- —— State ——

local state = {
	buf = -1,
	win = -1,
}

-- —— Helpers ——

local function is_alive_terminal(buf)
	if not vim.api.nvim_buf_is_valid(buf) or vim.bo[buf].buftype ~= "terminal" then
		return false
	end
	local chan = vim.bo[buf].channel
	return chan and chan > 0 and vim.fn.jobwait({ chan }, 0)[1] == -1
end

-- —— Core ——

local function create_window(buf)
	local cfg = M.config
	local width = math.floor(vim.o.columns * cfg.width)
	local height = math.floor(vim.o.lines * cfg.height)
	local col = math.floor((vim.o.columns - width) / 2)
	local row = math.floor((vim.o.lines - height) / 2)

	-- Reuse the existing buffer if valid, otherwise create a new scratch buffer
	local b = vim.api.nvim_buf_is_valid(buf) and buf or vim.api.nvim_create_buf(false, true)

	local win = vim.api.nvim_open_win(b, true, {
		relative = "editor",
		width = width,
		height = height,
		col = col,
		row = row,
		style = "minimal",
		border = cfg.border,
		title = cfg.title,
		title_pos = "center",
	})

	return { buf = b, win = win }
end

-- Toggle the floating terminal open/closed.
-- The shell session persists between toggles and restarts cleanly after exit.
function M.toggle()
	if vim.api.nvim_win_is_valid(state.win) then
		-- Window is visible -> hide it (session stays alive in the buffer)
		vim.api.nvim_win_hide(state.win)
		state.win = -1
	else
		-- Drop exited terminal buffers so reopening starts a fresh shell
		if vim.api.nvim_buf_is_valid(state.buf) and not is_alive_terminal(state.buf) then
			pcall(vim.api.nvim_buf_delete, state.buf, { force = true })
			state.buf = -1
		end

		-- Window is hidden -> reopen it (reuses live buffer so the shell session persists)
		local result = create_window(state.buf)
		state.buf = result.buf
		state.win = result.win

		-- Start a terminal only if the buffer is not already a live terminal
		if not is_alive_terminal(state.buf) then
			vim.cmd.terminal()
		end

		vim.cmd("startinsert")
	end
end

-- —— Setup ——

function M.setup(opts)
	M.config = vim.tbl_deep_extend("force", M.defaults, opts or {})

	vim.api.nvim_create_user_command("FloatTerm", M.toggle, {
		desc = "Toggle a floating terminal",
	})

	-- Normal mode only for leader keymap: binding <Space>* in terminal mode
	-- adds a timeoutlen pause to every spacebar press in every terminal.
	if M.config.keymap then
		vim.keymap.set("n", M.config.keymap, M.toggle, {
			silent = true,
			desc = "Toggle a floating terminal",
		})
	end

	-- Non-leader chord works from both normal and terminal modes without lag.
	if M.config.term_keymap then
		vim.keymap.set({ "n", "t" }, M.config.term_keymap, M.toggle, {
			silent = true,
			desc = "Toggle a floating terminal",
		})
	end
end

return M
