-- Jupyter notebook support glue.
--
-- Local plugin, wired in lua/plugins/notebook.lua together with the third-party
-- specs it drives (jupytext.nvim, molten-nvim, quarto-nvim). Modules:
--   notebook          setup(): provider, detection, :NewNotebook; setup_molten()
--   notebook.kernel   kernel discovery / picker / switch / venv registration / auto-init
--   notebook.cells    new cells, new .ipynb files
--   notebook.keymaps  buffer-local <leader>k* maps and cell text objects
--
-- Detection: a buffer is a notebook when its *file extension* is .ipynb
-- (jupytext.nvim loads it as a markdown buffer whose name keeps the .ipynb
-- path). Ordinary .md files are never treated as notebooks.
--
-- On detection the buffer gets `vim.b.notebook = true` and the `User
-- NotebookOpen` event fires, which is what lazy-loads molten-nvim and
-- quarto-nvim/otter.nvim (their lazy.nvim `event`). Nothing here runs at
-- startup beyond setting the provider path and registering one FileType autocmd.

local M = {}

local function is_notebook(buf)
  return vim.fn.fnamemodify(vim.api.nvim_buf_get_name(buf), ":e") == "ipynb"
end

--- Called at startup from the local plugin spec (lazy = false).
function M.setup()
  -- Python provider (molten-nvim remote plugin, jupytext). Isolated from project
  -- venvs; created by utils/jupyter/bootstrap-provider.sh (see utils/jupyter/README.md).
  -- Guarded so machines without the venv keep the no-provider behaviour.
  local nvim_py = vim.fn.expand("~/.venvs/nvim/bin/python")
  if vim.uv.fs_stat(nvim_py) then
    vim.g.python3_host_prog = nvim_py
  end

  local group = vim.api.nvim_create_augroup("UserNotebook", { clear = true })
  vim.api.nvim_create_user_command("NewNotebook", function(opts)
    require("notebook.cells").new_notebook(opts.args)
  end, { nargs = 1, complete = "file", desc = "Create an empty .ipynb and open it" })
  vim.keymap.set("n", "<leader>kn", function()
    vim.ui.input({ prompt = "New notebook path: ", completion = "file" }, function(path)
      if path then
        require("notebook.cells").new_notebook(path)
      end
    end)
  end, { desc = "Notebook: new notebook file" })
  -- FileType (not BufReadPost): jupytext's BufReadCmd sets the filetype last,
  -- and the extension check keeps ordinary markdown buffers out.
  vim.api.nvim_create_autocmd("FileType", {
    group = group,
    callback = function(args)
      if not is_notebook(args.buf) or vim.b[args.buf].notebook then
        return
      end
      vim.b[args.buf].notebook = true
      -- Synchronous: plugins listening on this event are loaded before it returns.
      vim.api.nvim_exec_autocmds("User", { pattern = "NotebookOpen", data = { buf = args.buf } })
      -- LSP in cells (quarto-nvim -> otter.nvim); no-op if quarto is absent.
      local ok, quarto = pcall(require, "quarto")
      if ok then
        quarto.activate()
      end
    end,
  })
end

local function attach(buf)
  require("notebook.keymaps").attach(buf)
  vim.schedule(function()
    require("notebook.kernel").auto_init(buf)
  end)
end

--- Called from the molten-nvim plugin spec `config` (i.e. once molten loads).
-- molten loads lazily on the first `User NotebookOpen`; that buffer already
-- exists, so attach it now and let the autocmd handle every later notebook.
function M.setup_molten()
  local kernel = require("notebook.kernel")
  -- molten 1.9.2's remove_comments relies on `metadata[1].range` from the
  -- `#offset!` directive, which newer Neovim no longer fills, so
  -- MoltenExportOutput crashed on any cell containing a comment (and nothing
  -- was written to the .ipynb). Same behaviour, but reads the range from the
  -- node itself. Pre-seeding package.loaded makes molten's `require` use it.
  package.loaded["remove_comments"] = {
    remove_comments = function(str, lang)
      local ok, parser = pcall(vim.treesitter.get_string_parser, str, lang)
      if not ok then
        return str
      end
      local root = parser:parse()[1]:root()
      local qok, query = pcall(vim.treesitter.query.parse, lang, "(comment) @c")
      if not qok then
        return str
      end
      local lines = vim.split(str, "\n")
      for _, node in query:iter_captures(root, str) do
        local row, col = node:range()
        lines[row + 1] = string.sub(lines[row + 1], 1, col)
      end
      lines = vim.tbl_filter(function(line)
        return line ~= ""
      end, lines)
      return table.concat(lines, "\n")
    end,
  }
  local group = vim.api.nvim_create_augroup("UserNotebookMolten", { clear = true })
  -- Outputs produced here go back into the .ipynb after jupytext wrote it.
  -- Only when a kernel is attached; ~0.5 s on large notebooks.
  -- Switch off with `let g:notebook_export_on_save = 0` (read once, here).
  if vim.g.notebook_export_on_save ~= false and vim.g.notebook_export_on_save ~= 0 then
    vim.api.nvim_create_autocmd("BufWritePost", {
      group = group,
      pattern = "*.ipynb",
      callback = function(args)
        if vim.b[args.buf].notebook and kernel.initialized() then
          vim.api.nvim_buf_call(args.buf, function()
            local ok, err = pcall(vim.cmd, "MoltenExportOutput!")
            if not ok then
              vim.notify("Notebook: export failed: " .. tostring(err), vim.log.levels.WARN)
            end
            -- jupytext.nvim compares the file mtime with the one it recorded on
            -- write; the export just changed the file, so refresh it or the next
            -- :w asks "file has been changed since reading it".
            local stat = vim.uv.fs_stat(vim.api.nvim_buf_get_name(args.buf))
            if stat then
              vim.b[args.buf].mtime = stat.mtime
            end
          end)
        end
      end,
    })
  end
  vim.api.nvim_create_autocmd("User", {
    group = group,
    pattern = "NotebookOpen",
    callback = function(args)
      attach((args.data and args.data.buf) or args.buf)
    end,
  })
  for _, buf in ipairs(vim.api.nvim_list_bufs()) do
    if vim.b[buf].notebook then
      attach(buf)
    end
  end
end

return M
