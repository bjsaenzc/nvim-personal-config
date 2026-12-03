-- Buffer-local keymaps for notebook buffers.
-- The <leader>k group label lives in lua/plugins/which-key.lua.

local M = {}

local function map(buf, mode, lhs, rhs, desc)
  vim.keymap.set(mode, lhs, rhs, { buffer = buf, silent = true, desc = "Notebook: " .. desc })
end

function M.attach(buf)
  local kernel = require("notebook.kernel")
  local cells = require("notebook.cells")

  -- Kernel (molten)
  map(buf, "n", "<leader>ki", kernel.init, "Init kernel (picker)")
  map(buf, "n", "<leader>ks", kernel.switch, "Switch kernel")
  map(buf, "n", "<leader>kk", kernel.register_venv, "Register $VIRTUAL_ENV as kernel")
  map(buf, "n", "<leader>kE", "<Cmd>MoltenImportOutput<CR>", "Import outputs from .ipynb")
  map(buf, "n", "<leader>kl", "<Cmd>MoltenEvaluateLine<CR>", "Run line")
  -- MoltenEvaluateVisual cannot take a range: clear it, run, restore selection.
  map(buf, "x", "<leader>kr", ":<C-u>MoltenEvaluateVisual<CR>gv<Esc>", "Run selection")
  map(buf, "n", "<leader>ko", "<Cmd>noautocmd MoltenEnterOutput<CR>", "Enter output window")
  map(buf, "n", "<leader>kh", "<Cmd>MoltenHideOutput<CR>", "Hide output")
  map(buf, "n", "<leader>kd", "<Cmd>MoltenDelete<CR>", "Delete cell output")
  map(buf, "n", "<leader>kR", "<Cmd>MoltenRestart<CR>", "Restart kernel")
  map(buf, "n", "<leader>kX", "<Cmd>MoltenRestart!<CR>", "Restart kernel + clear outputs")
  map(buf, "n", "<leader>kx", "<Cmd>MoltenInterrupt<CR>", "Interrupt kernel")
  map(buf, "n", "<leader>kq", "<Cmd>MoltenDeinit<CR>", "Shutdown kernel")
  map(buf, "n", "<leader>kI", "<Cmd>MoltenInfo<CR>", "Kernel info")

  -- Cell runner (quarto.runner -> molten): the fenced block under the cursor,
  -- everything above it, or the whole notebook.
  map(buf, "n", "<leader>kr", function() require("quarto.runner").run_cell() end, "Run cell")
  map(buf, "n", "<leader>ka", function() require("quarto.runner").run_above() end, "Run cells above")
  map(buf, "n", "<leader>kA", function() require("quarto.runner").run_all() end, "Run all cells")

  -- Cells as text objects / motions; a cell is defined in after/queries/markdown/textobjects.scm
  local sel = function(q) return function() require("nvim-treesitter-textobjects.select").select_textobject(q, "textobjects") end end
  local mv = function(fn, q) return function() require("nvim-treesitter-textobjects.move")[fn](q, "textobjects") end end
  map(buf, { "x", "o" }, "ij", sel("@code_cell.inner"), "Inner cell")
  map(buf, { "x", "o" }, "aj", sel("@code_cell.outer"), "Around cell")
  map(buf, { "n", "x", "o" }, "]j", mv("goto_next_start", "@code_cell.inner"), "Next cell")
  map(buf, { "n", "x", "o" }, "[j", mv("goto_previous_start", "@code_cell.inner"), "Previous cell")
  map(buf, "n", "<leader>kj", function()
    require("quarto.runner").run_cell()
    require("nvim-treesitter-textobjects.move").goto_next_start("@code_cell.inner", "textobjects")
  end, "Run cell and go to next")

  -- Editing / sync
  map(buf, "n", "<leader>kc", function() cells.new_cell("python") end, "New code cell below")
  map(buf, "n", "<leader>km", function() cells.new_cell("markdown") end, "New markdown cell below")
  map(buf, "n", "<leader>ke", "<Cmd>MoltenExportOutput!<CR>", "Export outputs to .ipynb")
end

return M
