-- Dashboard layout, art and its reopen helper live in lua/config/snacks-dashboard.lua
local dashboard = require("config.snacks-dashboard")

return {
	"folke/snacks.nvim",
	priority = 1000,
	lazy = false,
	---@type snacks.Config
	opts = {
		-- your configuration comes here
		-- or leave it empty to use the default settings
		-- refer to the configuration section below
		-- bigfile = { enabled = true },
		dashboard = dashboard.opts,
		explorer = { enabled = false },
		indent = { enabled = true }, -- sole indent-guide provider (indent-blankline removed, P2-03)
		input = { enabled = true },
		-- Enabled: powers vim.ui.select, the GitHub pickers (<leader>gh*), and
		-- aiswarm pickers, while telescope stays the primary file/grep finder (<leader>f*).
		picker = { enabled = true },
		notifier = { enabled = true },
		quickfile = { enabled = true },
		scope = { enabled = true },
		scroll = { enabled = true },
		statuscolumn = { enabled = true },
		words = { enabled = true },
		gh = { enabled = true },
		lazygit = { enabled = true },
	},
	keys = {
		{
			"<leader>ghi",
			function()
				Snacks.picker.gh_issue()
			end,
			desc = "GitHub Issues (open)",
		},
		{
			"<leader>ghI",
			function()
				Snacks.picker.gh_issue({ state = "all" })
			end,
			desc = "GitHub Issues (all)",
		},
		{
			"<leader>ghp",
			function()
				Snacks.picker.gh_pr()
			end,
			desc = "GitHub Pull Requests (open)",
		},
		{
			"<leader>ghP",
			function()
				Snacks.picker.gh_pr({ state = "all" })
			end,
			desc = "GitHub Pull Requests (all)",
		},
		{
			"<leader>Gf",
			function()
				Snacks.picker.git_files()
			end,
			desc = "Snacks: Git files picker",
		},
		{
			"<leader>gG",
			function()
				Snacks.lazygit()
			end,
			desc = "Snacks: Lazygit",
		}, -- not <leader>git: prefix-delays <leader>gi (goto implementation)
		{
			"<leader>Gs",
			function()
				Snacks.git.status()
			end,
			desc = "Snacks: Git status",
		},
		{ "<leader>bh", dashboard.open, desc = "Snacks: Open dashboard" },
	},
}
