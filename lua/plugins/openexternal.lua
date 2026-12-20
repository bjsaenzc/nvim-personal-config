return {
	dir = vim.fn.stdpath("config") .. "/lua/myPlugins/openexternal",
	name = "openexternal",
	event = "VeryLazy",
	config = function()
		require("openexternal").setup()
	end,
}
