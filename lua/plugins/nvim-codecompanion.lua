-- In-buffer AI pair programming: chat, inline edit_file diffs, action palette,
-- HTTP adapters (Anthropic, Gemini, OpenAI, Ollama), and ACP CLI agents.
-- Coexists with sidekick.nvim (<leader>a*) and aiswarm.nvim (<leader>A*) under <leader>C*.

--- Resolve an API key from the shell environment first, falling back to a lazy
--- macOS Keychain lookup (`security find-generic-password`) on Darwin.
---@param env_name string
---@return string
local function resolve_api_key(env_name)
	local val = os.getenv(env_name)
	if val and val ~= "" then
		return env_name
	end
	if vim.uv.os_uname().sysname == "Darwin" and vim.fn.executable("security") == 1 then
		return string.format("cmd:security find-generic-password -w -s %s 2>/dev/null", env_name)
	end
	return env_name
end

local snacks_slash_opts = {
	opts = {
		provider = "snacks",
	},
}

return {
	"olimorris/codecompanion.nvim",
	version = "^20.0.0",
	dependencies = {
		"nvim-lua/plenary.nvim",
		"nvim-treesitter/nvim-treesitter",
	},
	cmd = {
		"CodeCompanion",
		"CodeCompanionChat",
		"CodeCompanionActions",
		"CodeCompanionCmd",
	},
	keys = {
		{
			"<leader>Cc",
			"<cmd>CodeCompanionChat Toggle<cr>",
			mode = { "n", "x" },
			desc = "CodeCompanion: Toggle chat",
		},
		{
			"<leader>Cn",
			"<cmd>CodeCompanionChat<cr>",
			mode = "n",
			desc = "CodeCompanion: New chat",
		},
		{
			"<leader>Ca",
			"<cmd>CodeCompanionChat Add<cr>",
			mode = "x",
			desc = "CodeCompanion: Add selection to chat",
		},
		{
			"<leader>Ci",
			":CodeCompanion<cr>",
			mode = { "n", "x" },
			silent = true,
			desc = "CodeCompanion: Inline prompt",
		},
		{
			"<leader>CA",
			"<cmd>CodeCompanionActions<cr>",
			mode = { "n", "x" },
			desc = "CodeCompanion: Action palette",
		},
		{
			"<leader>Cp",
			":CodeCompanionCmd ",
			mode = "n",
			desc = "CodeCompanion: Generate Ex command",
		},
	},
	opts = function()
		local adapters = require("codecompanion.adapters")

		return {
			adapters = {
				http = {
					opts = {
						show_presets = false,
						show_model_choices = true,
					},
					anthropic = function()
						return adapters.extend("anthropic", {
							env = {
								api_key = resolve_api_key("ANTHROPIC_API_KEY"),
							},
						})
					end,
					gemini = function()
						return adapters.extend("gemini", {
							env = {
								api_key = resolve_api_key("GEMINI_API_KEY"),
							},
						})
					end,
					openai = function()
						return adapters.extend("openai", {
							env = {
								api_key = resolve_api_key("OPENAI_API_KEY"),
							},
						})
					end,
					ollama = function()
						return adapters.extend("ollama", {
							env = {
								url = os.getenv("OLLAMA_HOST") or "http://127.0.0.1:11434",
							},
						})
					end,
				},
				acp = {
					opts = {
						show_presets = false,
					},
					claude_code = function()
						return adapters.extend("claude_code", {
							env = {
								ANTHROPIC_API_KEY = resolve_api_key("ANTHROPIC_API_KEY"),
							},
						})
					end,
					gemini_cli = function()
						return adapters.extend("gemini_cli", {
							env = {
								GEMINI_API_KEY = resolve_api_key("GEMINI_API_KEY"),
							},
						})
					end,
					codex = function()
						return adapters.extend("codex", {
							env = {
								OPENAI_API_KEY = resolve_api_key("OPENAI_API_KEY"),
							},
						})
					end,
				},
			},

			interactions = {
				chat = {
					adapter = "anthropic",
					slash_commands = {
						["buffer"] = snacks_slash_opts,
						["file"] = snacks_slash_opts,
						["help"] = snacks_slash_opts,
						["symbols"] = snacks_slash_opts,
					},
				},
				inline = {
					adapter = "anthropic",
				},
				cmd = {
					adapter = "anthropic",
				},
				shared = {
					keymaps = {
						always_accept = { modes = { n = "g1" } },
						accept_change = { modes = { n = "g2" } },
						reject_change = { modes = { n = "g3" } },
						accept_hunk = { modes = { n = "gda" } },
						reject_hunk = { modes = { n = "gdr" } },
					},
				},
			},

			display = {
				action_palette = {
					provider = "snacks",
					opts = {
						show_preset_actions = true,
						show_preset_prompts = true,
						show_preset_rules = true,
						title = "CodeCompanion Actions",
					},
				},
				chat = {
					window = {
						layout = "vertical",
						position = "right",
						width = 0.45, -- matches sidekick.nvim 45% right split width
						opts = {
							breakindent = true,
							linebreak = true,
							number = false,
							relativenumber = false,
							signcolumn = "no",
							wrap = true,
						},
					},
				},
				diff = {
					enabled = true,
				},
			},

			rules = {
				default = {
					description = "Project AI engineering rules",
					files = {
						"AGENTS.md",
						"CLAUDE.md",
						".cursorrules",
					},
				},
				opts = {
					chat = {
						enabled = true,
					},
				},
			},
		}
	end,
	config = function(_, opts)
		require("codecompanion").setup(opts)

		-- Close scratch chat splits before persistence.nvim writes session files,
		-- preventing blank unnamed windows on `<leader>qs` session restore.
		vim.api.nvim_create_autocmd("VimLeavePre", {
			group = vim.api.nvim_create_augroup("UserCodeCompanionSessionClean", { clear = true }),
			callback = function()
				for _, win in ipairs(vim.api.nvim_list_wins()) do
					local buf = vim.api.nvim_win_get_buf(win)
					if vim.bo[buf].filetype == "codecompanion" and #vim.api.nvim_list_wins() > 1 then
						pcall(vim.api.nvim_win_close, win, true)
					end
				end
			end,
		})
	end,
}
