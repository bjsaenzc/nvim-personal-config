return {
  -- 1. The Rust plugin itself
  {
    'mrcjkb/rustaceanvim',
    version = '^6', -- Recommended
    lazy = false, -- This plugin is already lazy
    -- Set vim.g.rustaceanvim in init as a function so it exists before
    -- ftplugin/rust.lua runs (e.g. `nvim src/main.rs`) while deferring
    -- require('rustaceanvim.executors') until the plugin is on rtp.
    -- Formatting on save is handled once by conform.nvim (lsp_format = "fallback").
    init = function()
      vim.g.rustaceanvim = function()
        return {
          tools = {
            executor = require('rustaceanvim.executors').termopen,
          },
          server = {
            on_attach = function(_, bufnr)
              local map = function(keys, func, desc)
                vim.keymap.set('n', keys, func, { buffer = bufnr, desc = 'Rust: ' .. desc })
              end

              map('<leader>ca', function() vim.cmd.RustLsp('codeAction') end, 'Code Action')
              map('<leader>dr', function() vim.cmd.RustLsp('debuggables') end, 'Debuggables')
              map('<leader>rx', function() vim.cmd.RustLsp('runnables') end, 'Runnables') -- not <leader>rr: that is LSP rename
              map('K', function() vim.cmd.RustLsp({ 'hover', 'actions' }) end, 'Hover Actions')
            end,
            default_settings = {
              ['rust-analyzer'] = {
                cargo = {
                  allFeatures = true,
                  loadOutDirsFromCheck = true,
                  buildScripts = {
                    enable = true,
                  },
                },
                -- Add clippy lints for Rust (modern shape: checkOnSave is a boolean,
                -- the command lives in the separate `check` table)
                checkOnSave = true,
                check = {
                  allFeatures = true,
                  command = 'clippy',
                  extraArgs = { '--no-deps' },
                },
                procMacro = {
                  enable = true,
                  ignored = {
                    ['async-trait'] = { 'async_trait' },
                    ['napi-derive'] = { 'napi' },
                    ['async-recursion'] = { 'async_recursion' },
                  },
                },
              },
            },
          },
          -- DAP: no explicit adapter needed — rustaceanvim auto-discovers the
          -- Mason-installed codelldb (same binary lua/config/dap/c.lua uses).
        }
      end
    end,
  },

  -- 2. Crates.nvim (Highly recommended for Cargo.toml)
  {
    'saecki/crates.nvim',
    tag = 'stable',
    event = { 'BufRead Cargo.toml' },
    config = function()
      require('crates').setup()
    end,
  },

  -- (rust/toml/ron treesitter parsers live in nvim-treesitter.lua's
  -- ensure_installed list — the main branch has no opts.ensure_installed
  -- to extend from a sub-spec.)
}
