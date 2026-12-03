-- Jupyter notebooks: every plugin spec in one place.
--   notebook       local glue (lua/myPlugins/notebook): detection, kernels, cells, keymaps
--   jupytext.nvim  .ipynb <-> markdown on read/write
--   molten-nvim    kernel execution, inline outputs/images
--   quarto-nvim    LSP in code cells via otter.nvim + cell runner
-- Outside this file, only two integration points: format-on-save is skipped
-- for `vim.b.notebook` buffers (conform-nvim.lua) and the <leader>k group
-- label (which-key.lua). Setup docs: utils/jupyter/README.md.
return {
  -- Local glue. Not lazy-loaded: setup() sets python3_host_prog and registers
  -- the FileType detection that fires `User NotebookOpen`, both of which must
  -- exist before the first .ipynb is read. It also puts the plugin's after/
  -- (cell textobjects query) on the runtimepath early, before treesitter can
  -- cache the markdown textobjects query without it.
  {
    dir = vim.fn.stdpath("config") .. "/lua/myPlugins/notebook",
    name = "notebook",
    lazy = false,
    config = function()
      require("notebook").setup()
    end,
  },

  -- goerz port: `--update` keeps outputs, execution counts and metadata in the
  -- .ipynb across saves. Not lazy-loaded on purpose: it owns `BufReadCmd *.ipynb`
  -- and must exist before the first :edit (cost: one require, no startup work).
  {
    "goerz/jupytext.nvim",
    lazy = false,
    opts = {
      jupytext = vim.fn.expand("~/.venvs/nvim/bin/jupytext"),
      format = "markdown",
      update = true, -- jupytext --update: preserve outputs/metadata
      -- Synchronous write (default is an undocumented async one): the plugin
      -- fires BufWritePost as soon as the converter is *started*, and the
      -- export-on-save in notebook.setup_molten() would then read the stale
      -- .ipynb and bail with "No cell matching". Costs ~0.3 s per :w.
      async_write = false,
      autosync = false, -- no paired .py/.ipynb files
      handle_url_schemes = true, -- fugitive:// and oil:// buffers
    },
  },

  -- molten is a pynvim *remote plugin*: commands come from a generated manifest
  -- (`:UpdateRemotePlugins`, run by the `build` hook after install/update) and
  -- the Python host (vim.g.python3_host_prog, set by notebook.setup()) starts on
  -- first use. Lazy-loaded by the `User NotebookOpen` event, and on python
  -- buffers for ad-hoc `# %%` use.
  --
  -- Do NOT add `cmd = { "MoltenInit" }`: the manifest already defines the real
  -- command at startup; lazy's stub would shadow it and delete it on load
  -- (E492: Not an editor command: MoltenInit).
  {
    "benlubas/molten-nvim",
    version = "^1.0.0",
    build = ":UpdateRemotePlugins",
    event = "User NotebookOpen",
    ft = { "python" },
    dependencies = { "3rd/image.nvim" },
    init = function()
      -- g: variables must exist before the plugin loads.
      -- `or`: lets a pre-set value win (e.g. --cmd "let g:molten_image_provider='none'"
      -- for headless checks where no terminal can draw images).
      vim.g.molten_image_provider = vim.g.molten_image_provider or "image.nvim"
      vim.g.molten_output_win_max_height = 20
      vim.g.molten_auto_open_output = false -- outputs live inline as virt lines…
      vim.g.molten_virt_text_output = true -- …like a notebook; <leader>ko opens the float
      vim.g.molten_virt_lines_off_by_1 = true -- align virt lines under the closing ```
      vim.g.molten_wrap_output = true
      vim.g.molten_use_border_highlights = true
      vim.g.molten_output_show_more = true
      vim.g.molten_auto_image_popup = false
    end,
    config = function()
      require("notebook").setup_molten()
    end,
  },

  -- quarto-nvim drives otter.nvim, which mirrors each fenced ```python block
  -- into a hidden buffer, attaches the normal servers (basedpyright + ruff)
  -- there and proxies completion, hover, diagnostics and go-to back into the
  -- notebook. otter registers as an LSP client, so blink's `lsp` source and the
  -- LspAttach keymaps work unchanged. Also provides the cell runner used by
  -- <leader>kr/ka/kA (backend: molten). The quarto CLI is NOT required.
  {
    "quarto-dev/quarto-nvim",
    event = "User NotebookOpen",
    ft = { "quarto" },
    dependencies = { "jmbuhr/otter.nvim", "nvim-treesitter/nvim-treesitter" },
    opts = {
      lspFeatures = {
        enabled = true,
        languages = { "python" }, -- add "r", "julia", "bash" when such kernels exist
        chunks = "all", -- ```python fences, not only ```{python}
        diagnostics = { enabled = true, triggers = { "BufWritePost" } },
        completion = { enabled = true },
      },
      codeRunner = {
        enabled = true,
        default_method = "molten",
        never_run = { "yaml" },
      },
    },
  },
}
