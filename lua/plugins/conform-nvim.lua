-- Formatting (conform.nvim)
return {
	"stevearc/conform.nvim",
	event = { "BufWritePre" },
	cmd = { "ConformInfo" },
	keys = {
		{
			"<leader>jf",
			function()
				require("conform").format({ async = true, lsp_format = "fallback" })
			end,
			mode = "",
			desc = "Format buffer",
		},
	},
	opts = {
		-- prettierd falls back to prettier if prettierd is unavailable.
		formatters_by_ft = {
			javascript = { "prettierd", "prettier", stop_after_first = true },
			javascriptreact = { "prettierd", "prettier", stop_after_first = true },
			typescript = { "prettierd", "prettier", stop_after_first = true },
			typescriptreact = { "prettierd", "prettier", stop_after_first = true },
			json = { "prettierd", "prettier", stop_after_first = true },
			jsonc = { "prettierd", "prettier", stop_after_first = true },
			css = { "prettierd", "prettier", stop_after_first = true },
			scss = { "prettierd", "prettier", stop_after_first = true },
			html = { "prettierd", "prettier", stop_after_first = true },
			-- prettierd formats, then markdownlint --fix cleans style violations.
			-- (No prettier fallback here: stop_after_first would skip markdownlint,
			-- and Mason guarantees prettierd exists.)
			markdown = { "prettierd", "markdownlint" },
			yaml = { "prettierd", "prettier", stop_after_first = true },
			lua = { "stylua" },
			python = { "ruff_organize_imports", "ruff_format" },
			c = { "clang_format" },
			cpp = { "clang_format" },
			tex = { "latexindent" },
		},
		format_on_save = function(bufnr)
			-- Let your Go autocmd / gopls own formatting for Go.
			if vim.bo[bufnr].filetype == "go" then
				return nil
			end
			-- Jupyter notebooks (markdown via jupytext.nvim): prettierd/markdownlint
			-- must not rewrite cells on the way back to .ipynb.
			if vim.b[bufnr].notebook then
				return nil
			end
			return { timeout_ms = 1000, lsp_format = "fallback" }
		end,
	},
}
