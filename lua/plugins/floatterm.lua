return {
	dir = vim.fn.stdpath("config") .. "/lua/myPlugins/floatterm",
	name = "floatterm",
	cmd = "FloatTerm",
	keys = {
		{
			"<leader>te",
			function()
				require("floatterm").toggle()
			end,
			mode = "n",
			desc = "Toggle a floating terminal",
		},
		{
			"<M-t>",
			function()
				require("floatterm").toggle()
			end,
			mode = { "n", "t" },
			desc = "Toggle a floating terminal",
		},
	},
	config = function()
		require("floatterm").setup({
			width = 0.9,
			height = 0.9,
			-- border = "rounded",
			-- title = "Terminal",
			-- keymap = "<leader>te",
			-- term_keymap = "<M-t>",
		})
	end,
}
