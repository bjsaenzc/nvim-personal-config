-- Markdown specific settings (buffer-local only — must not leak to other buffers)
vim.opt_local.wrap = true        -- Wrap text
vim.opt_local.breakindent = true -- Match indent on line break
vim.opt_local.linebreak = true   -- Line break on whole words

-- Allow j/k on wrapped lines while keeping count motions (e.g. 5j, 10k) intact
vim.keymap.set("n", "j", "v:count == 0 ? 'gj' : 'j'", { buffer = true, expr = true, silent = true })
vim.keymap.set("n", "k", "v:count == 0 ? 'gk' : 'k'", { buffer = true, expr = true, silent = true })

-- Spell check: dictionaries only — spell itself starts OFF so reading isn't
-- interrupted. Toggle with <leader>ms (lua/plugins/nvim-rendermarkdown.lua).
vim.opt_local.spelllang = { "en_us", "es" }
