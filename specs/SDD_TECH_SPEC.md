# SDD Technical Specification — Neovim Codebase Hardening & Kulala Removal

> **Status**: Draft (ready for execution)
> **Source**: [CODEBASE_ANALYSIS.md](CODEBASE_ANALYSIS.md)
> **Implementation Plan**: [SDD_PLAN.md](SDD_PLAN.md)
> **Target Runtime**: Neovim >= 0.11 (tested on 0.12-dev nightly), Ghostty, tmux >= 3.3, `lazy.nvim`
> **Writing Style**: ASD-STE100 (Simplified Technical English)

---

## 1. Purpose and Scope

This specification defines the technical changes needed to fix all verified bugs, resolve plugin and keymap conflicts, remove `kulala.nvim`, and bring repository hygiene and documentation in sync with the real code.

### 1.1 In Scope

- Full removal of `kulala.nvim` and all its keymaps, groups, and docs.
- Fix all 11 functional bugs recorded in [CODEBASE_ANALYSIS.md](CODEBASE_ANALYSIS.md) Section 3.1.
- Fix plugin integration conflicts (Rust formatting, DAP adapters, Neotest DAP, Java LSP, Telescope extensions, `netrw`, `vim-commentary`, `gitgraph`, `nvim-colorizer`, `vim-fugitive`, Treesitter parsers, `augroup` hygiene).
- Keymap architecture fixes (the `<leader>b` prefix collision, `which-key` groups, terminal-to-tmux navigation, Markdown count motions).
- Repository cleanup (`.gitignore` vs `lazy-lock.json`, filename typo, dead themes, stray `.DS_Store`, `README.md` sync, underlying dependency versions in `README.md` and `utils/ide-stack.md`, and upstream credits).

### 1.2 Out of Scope (Non-Goals)

- Installing a new REST client plugin to replace `kulala.nvim` (deferred until the repo owner picks one).
- Changing the active colorscheme choice away from `arctic.nvim` (only dead commented blocks are removed; the owner keeps control of theme selection).
- Modifying external repositories (`bjsaenzc/aiswarm.nvim`).
- Rewriting `lua/myPlugins/notebook` or `lua/myPlugins/openexternal` architectures (only targeted fixes apply).

### 1.3 Overriding Constraints

1. **Owner-only Git policy**: Only the repository owner runs git write operations (`git add`, `git commit`, `git checkout`, `git merge`, `git push`, PR creation). Execution steps change working-tree files only.
2. **Startup performance budget**: Startup time and startup plugin count must stay equal to or lower than baseline after every phase.
3. **Zero broken headless boot**: `nvim --headless "+lua print('OK')" +qa` must exit with code `0` and no error output after every change.
4. **Atomic rollback**: Every requirement maps to a self-contained task that can be reverted in one commit.

---

## 2. Requirements and Traceability Matrix

| Req ID | Analysis Ref | Severity | Summary | Affected Files |
| --- | --- | --- | --- | --- |
| `REQ-01` | 3.2, 3.3, 4-P1.1 | High | Remove `kulala.nvim` completely (license requirement). | `lua/plugins/kulala-nvim.lua`, `lua/core/keymaps.lua`, `lua/plugins/which-key.lua`, `README.md`, `lazy-lock.json` |
| `REQ-02` | 3.1, 4-P1.2 | High | Fix `<leader>ts` so it switches to the selected target tab before `vsplit`. | `lua/core/keymaps.lua` |
| `REQ-03` | 3.1, 4-P1.3 | High | Remove `<Space>te` from terminal mode and recover cleanly when the shell exits. | `lua/myPlugins/floatterm/lua/floatterm.lua`, `lua/plugins/floatterm.lua` |
| `REQ-04` | 3.1, 4-P1.4 | High | Fix invalid `ltex_plus` `settings.ltex` table structure. | `lua/plugins/nvim-lspconfig.lua` |
| `REQ-05` | 3.1, 4-P1.5 | High | Load `telescope-fzf-native` and `telescope-dap` extensions in Telescope. | `lua/plugins/telescope-nvim.lua`, `lua/config/dap/init.lua` |
| `REQ-06` | 3.1, 3.3, 4-P1.6 | High | Disable `netrw` in `init` and set `view.width = 60` in `nvim-tree.lua`. | `lua/plugins/nvim-tree.lua`, `lua/core/keymaps.lua` |
| `REQ-07` | 3.1, 4-P1.7 | Medium | Guard `<leader>bo` against unlisted, modified, or special buffers. | `lua/core/keymaps.lua` |
| `REQ-08` | 3.1, 3.4, 4-P1.8 | Medium | Fix `bind h` quote typo, `bind H` resize overwrite, and dead TPM lines in `tmux.conf`. | `utils/tmux/tmux.conf`, `utils/tmux/README.md` |
| `REQ-09` | 3.1, 4-P1.9 | Medium | Scope `notebook` `auto_init` check to `buf` and cap `nvim-diagram` timer retries. | `lua/myPlugins/notebook/lua/notebook/kernel.lua`, `lua/plugins/nvim-diagram.lua` |
| `REQ-10` | 3.3, 4-P2.1 | High | Fix `<leader>b` prefix collision by moving DAP breakpoints under `<leader>d*`. | `lua/plugins/nvim-dap.lua`, `lua/config/dap/init.lua`, `README.md` |
| `REQ-11` | 3.2, 4-P2.2 | High | Stop Rust double formatting on save and move `vim.g.rustaceanvim` to `init`. | `lua/plugins/nvim-rustaceanvim.lua` |
| `REQ-12` | 3.2, 4-P2.3 | High | Fix Python DAP (`debugpy` path, FastAPI `--reload`), adapter aliases, `launch.json` loading, visual `<leader>dE`, and Neotest DAP dependency. | `lua/config/dap/python.lua`, `lua/config/dap/init.lua`, `lua/plugins/nvim-dap.lua`, `lua/plugins/neotest.lua` |
| `REQ-13` | 3.2, 4-P2.4 | Medium | Pass `blink.cmp` capabilities to `jdtls` and guard against missing `jdtls` binary. | `ftplugin/java.lua` |
| `REQ-14` | 3.2, 4-P2.5 | Medium | Remove redundant `vim-commentary.lua` and use native Neovim commenting. | `lua/plugins/vim-commentary.lua`, `lazy-lock.json` |
| `REQ-15` | 3.2, 4-P2.6 | Medium | Add `augroup` wrappers to all bare autocmds and persist `gitgraph` highlights on `ColorScheme`. | `lua/core/autocmds.lua`, `lua/plugins/nvim-lspconfig.lua`, `lua/plugins/nvim-gitgraph.lua` |
| `REQ-16` | 3.2, 4-P2.7 | Medium | Fix LSP/Mason duplicates (`mason.setup`, `diagnostic.config`, `basedpyright`/`ruff`, `mason-org` repo URL) and document JS/TS save order. | `lua/plugins/nvim-lspconfig.lua`, `lua/core/options.lua`, `lua/plugins/mason-tool-installer.lua` |
| `REQ-17` | 3.2, 4-P2.7 | Medium | Fix Markdown `j`/`k` count motions, terminal-to-tmux navigation, missing Treesitter parsers (`cpp`, `xml`), and Fugitive commands. | `ftplugin/markdown.lua`, `lua/core/autocmds.lua`, `lua/plugins/nvim-treesitter.lua`, `lua/plugins/nvim-fugitive.lua` |
| `REQ-18` | 3.2, 3.3, 4-P2.7 | Low | Lazy-load `openexternal`, migrate `nvim-colorizer` to `catgoose/nvim-colorizer.lua` with scoped `names`, and add missing `which-key` groups. | `lua/plugins/openexternal.lua`, `lua/myPlugins/openexternal/lua/openexternal.lua`, `lua/plugins/nvchad-nvim-colorizer.lua`, `lua/plugins/which-key.lua` |
| `REQ-19` | 3.4, 4-P3.1 | High | Fix `.gitignore` vs tracked `lazy-lock.json` conflict. | `.gitignore` |
| `REQ-20` | 3.4, 4-P3.2 | Low | Rename `nvim-blimk-cmp.lua`, remove dead themes in `colorscheme.lua`, delete `.DS_Store`, clean up `nvim-sidekick.lua`. | `lua/plugins/nvim-blimk-cmp.lua`, `lua/plugins/colorscheme.lua`, `lua/myPlugins/.DS_Store`, `lua/plugins/nvim-sidekick.lua` |
| `REQ-21` | 3.4, 5, 4-P3.3 | Medium | Update `README.md` to match real code and add `Credits` for `bcampolo/nvim-starter-kit`. | `README.md`, `lua/plugins/nvim-snacks.lua` |
| `REQ-22` | User request (2026-12-20) | Medium | Update underlying software dependency versions (`lua`, `tmux`, `latexmk`/TeX Live, `ripgrep`, `lazygit`, `tree-sitter`, `d2`, `uv`, `python3`, `git`, `fd`, `magick`, `clang-format`, `coreutils`, `cmake`) across `README.md` and `utils/ide-stack.md`. | `README.md`, `utils/ide-stack.md` |

---

## 3. Detailed Technical Design

### 3.1 REST Client Removal (`REQ-01`)

- **Problem**: `mistweaverco/kulala.nvim` releases after `v5.3.4` need `kulala-core` and a license token. Pinning commit `6656c9d` stops all security and Neovim-compatibility updates.
- **Target Design**:
  1. Delete `lua/plugins/kulala-nvim.lua`.
  2. Delete the nine `<leader>R*` mappings from `lua/core/keymaps.lua`.
  3. Delete `{ "<leader>R", group = "REST (kulala)" }` from `lua/plugins/which-key.lua`.
  4. Remove all Kulala references from `README.md`.
  5. Run `:Lazy clean` so `kulala.nvim` leaves `lazy-lock.json` and disk.
- **Replacement Policy**: No replacement plugin is added in this spec. If REST testing is needed later, add an open-source plugin (`rest.nvim` or `hurl.nvim`) in a separate spec.

### 3.2 Core Keymaps and Autocommands (`REQ-02`, `REQ-07`, `REQ-15`, `REQ-17`)

#### `<leader>ts` — Move Current Tab Into Target Tab (`REQ-02`)

- **Current Bug**: Prompts for `target`, calls `vim.cmd("tabclose")`, and runs `vsplit` without ever calling `tabnext`.
- **Target Logic**:
  1. Capture `local current_tab = vim.fn.tabpagenr()` and `local bufnr = vim.api.nvim_get_current_buf()`.
  2. Check that `target` is an integer in `[1, total_tabs]` and `target ~= current_tab`. If `target == current_tab`, notify `"Already in tab " .. target` and return.
  3. Run `vim.cmd("tabclose")`.
  4. Compute `local dest = target > current_tab and (target - 1) or target`.
  5. Run `vim.cmd("tabnext " .. dest)`, then `vim.cmd("vsplit")`, then `vim.api.nvim_set_current_buf(bufnr)`.

#### `<leader>bo` — Safe Close Other Buffers (`REQ-07`)

- **Target Logic**:
  - Iterate `vim.api.nvim_list_bufs()`.
  - Skip `buf == current`, invalid buffers, unlisted buffers (`not vim.bo[buf].buflisted`), and modified buffers (`vim.bo[buf].modified`).
  - Delete eligible buffers via `pcall(vim.api.nvim_buf_delete, buf, {})`.
  - If any modified buffers were skipped, call `vim.notify` with the skipped count so the user knows why they stayed open.

#### `TermOpen` Autocommand and Tmux Navigation (`REQ-15`, `REQ-17`)

- Wrap `TermOpen` in `vim.api.nvim_create_augroup("UserTerminalKeymaps", { clear = true })`.
- Replace `<C-h/j/k/l>` terminal-mode mappings with tmux-aware commands:
  ```lua
  vim.keymap.set("t", "<C-h>", [[<C-\><C-n><cmd>TmuxNavigateLeft<cr>]], opts)
  vim.keymap.set("t", "<C-j>", [[<C-\><C-n><cmd>TmuxNavigateDown<cr>]], opts)
  vim.keymap.set("t", "<C-k>", [[<C-\><C-n><cmd>TmuxNavigateUp<cr>]], opts)
  vim.keymap.set("t", "<C-l>", [[<C-\><C-n><cmd>TmuxNavigateRight<cr>]], opts)
  ```
- Because `vim-tmux-navigator` declares `cmd = { "TmuxNavigateLeft", ... }`, calling those commands from a terminal buffer lazy-loads the plugin automatically and jumps into adjacent tmux panes when at a Neovim edge.

#### Markdown Wrapped Navigation (`REQ-17`)

- In `ftplugin/markdown.lua`, replace unconditional `j`/`k` mappings with:
  ```lua
  vim.keymap.set("n", "j", "v:count == 0 ? 'gj' : 'j'", { buffer = true, expr = true, silent = true })
  vim.keymap.set("n", "k", "v:count == 0 ? 'gk' : 'k'", { buffer = true, expr = true, silent = true })
  ```

### 3.3 Local Plugins and Async Timers (`REQ-03`, `REQ-09`, `REQ-18`)

#### `floatterm` (`REQ-03`)

- **Terminal-mode lag fix**: Remove `"t"` from `<leader>te`. Bind `M.config.keymap` (`<leader>te`) in normal mode (`"n"`) only. Add an optional `M.defaults.term_keymap = "<M-t>"` (a non-leader chord) bound in `{ "n", "t" }` so the user can toggle closed from inside the terminal without causing spacebar delay.
- **Dead shell recovery**: Add helper `is_alive_terminal(buf)`:
  ```lua
  local function is_alive_terminal(buf)
    if not vim.api.nvim_buf_is_valid(buf) or vim.bo[buf].buftype ~= "terminal" then
      return false
    end
    local chan = vim.bo[buf].channel
    return chan and chan > 0 and vim.fn.jobwait({ chan }, 0)[1] == -1
  end
  ```
  If `state.buf` is valid but `not is_alive_terminal(state.buf)`, delete the dead buffer (`pcall(vim.api.nvim_buf_delete, state.buf, { force = true })`) and create a fresh scratch buffer before running `vim.cmd.terminal()`.
- **Lazy loading**: In `lua/plugins/floatterm.lua`, remove `lazy = false` and use `cmd = "FloatTerm"` plus `keys` (`<leader>te` in `"n"`, `<M-t>` in `{ "n", "t" }`).

#### `openexternal` (`REQ-18`)

- Update `lua/plugins/openexternal.lua` from `lazy = false` to `event = "VeryLazy"`.
- Inside `openexternal.lua`'s `M.setup(opts)`, after registering the `FileType` and `BufReadPost` autocmds, attach viewer keymaps to any already-loaded matching buffer so opening `nvim paper.tex` directly on CLI still gets `<leader>os` and `<leader>op`.
- Update the top header docstring from `require("user.external").setup()` to `require("openexternal").setup()`.

#### `notebook` Async Kernel Check (`REQ-09`)

- In `lua/myPlugins/notebook/lua/notebook/kernel.lua`, add `M.initialized(buf)`:
  ```lua
  function M.initialized(buf)
    local ok, status = pcall(require, "molten.status")
    if not ok then
      return false
    end
    if buf and vim.api.nvim_buf_is_valid(buf) then
      return vim.api.nvim_buf_call(buf, function()
        return status.initialized() == "Molten"
      end)
    end
    return status.initialized() == "Molten"
  end
  ```
- Pass `buf` into `M.initialized(buf)` inside `auto_init(buf)` and inside the polling timer callback.

#### `nvim-diagram` Timer Cap (`REQ-09`)

- In `lua/plugins/nvim-diagram.lua` (`<leader>KO`), track `local tries = 0` with `local max_tries = 300` (30 seconds at 100 ms interval).
- When `tries >= max_tries`, stop and close the timer and show a warning via `vim.notify`.

### 3.4 LSP, Mason, Formatting, and Treesitter (`REQ-04`, `REQ-11`, `REQ-13`, `REQ-15`, `REQ-16`, `REQ-17`)

#### `ltex_plus` Configuration (`REQ-04`)

- Replace:
  ```lua
  ltex = {
    language = "en-US",
    "es",
  },
  ```
  with:
  ```lua
  ltex = {
    -- Use "auto" for automatic English/Spanish detection, or pin "en-US" / "es".
    language = "auto",
  },
  ```
  (Note: `"auto"` matches the user's bilingual English + Spanish workflow seen in `ftplugin/markdown.lua`; if the user prefers English-only grammar checks, change `"auto"` to `"en-US"`.)

#### Mason and LSP Cleanup (`REQ-15`, `REQ-16`)

1. In `lua/plugins/nvim-lspconfig.lua`:
   - Change `"williamboman/mason-lspconfig.nvim"` to `"mason-org/mason-lspconfig.nvim"`.
   - Remove the duplicate `require("mason").setup()` call (already run by `lua/plugins/nvim-mason.lua` via `opts = {}`), and add `"mason-org/mason.nvim"` to `nvim-lspconfig.lua` `dependencies` so load order is explicit.
   - Wrap the Go `BufWritePre` autocmd in `vim.api.nvim_create_augroup("UserGoFormatOnSave", { clear = true })`.
   - Wrap the ESLint `BufWritePre` autocmd in `vim.api.nvim_create_augroup("UserEslintFixOnSave", { clear = true })`.
   - Document clearly that ESLint runs on `BufWritePre` before Prettier, or keep ESLint fix-all in `conform.nvim` / `BufWritePre` with an explicit comment on execution order.
2. In `lua/core/options.lua`:
   - Remove the redundant `vim.diagnostic.config({ float = { border = "rounded" } })` block (`nvim-lspconfig.lua` owns full `vim.diagnostic.config`).
3. In `lua/plugins/mason-tool-installer.lua`:
   - Remove `basedpyright` and `ruff` from `ensure_installed` (already guaranteed by `mason-lspconfig`'s `ensure_installed`).

#### Rust Single Formatter and `init` Timing (`REQ-11`)

- **Decision**: Let `conform.nvim` be the single `BufWritePre` formatting entry point for Rust (via `lsp_format = "fallback"`).
- **Changes**:
  1. In `lua/plugins/nvim-rustaceanvim.lua`, move `vim.g.rustaceanvim = { ... }` from `config = function()` into `init = function()`.
  2. Remove the `RustFormatting` `BufWritePre` autocmd from `server.on_attach` (and remove `format_sync_grp`).
  3. Result: saving a `.rs` file calls `rust-analyzer` formatting exactly once (via `conform.nvim`'s `lsp_format = "fallback"`), and `vim.g.rustaceanvim` is guaranteed to exist before `ftplugin/rust.lua` runs on direct CLI opens (`nvim src/main.rs`).

#### Java `jdtls` Capabilities and Binary Guard (`REQ-13`)

- In `ftplugin/java.lua`:
  1. Check `local jdtls_bin = vim.fn.stdpath("data") .. "/mason/bin/jdtls"` and return early with a one-time warning if `vim.fn.executable(jdtls_bin) ~= 1`.
  2. Get capabilities via `local ok_blink, blink = pcall(require, "blink.cmp")` and pass `capabilities = ok_blink and blink.get_lsp_capabilities() or nil` to `jdtls.start_or_attach(...)`.

#### Treesitter Parsers (`REQ-17`)

- Add `'cpp'` and `'xml'` to `ensure_installed` in `lua/plugins/nvim-treesitter.lua`.

### 3.5 Navigation, Search, Explorer, and UI Plugins (`REQ-05`, `REQ-06`, `REQ-14`, `REQ-15`, `REQ-17`, `REQ-18`)

#### Telescope Extensions (`REQ-05`)

- In `lua/plugins/telescope-nvim.lua`, add a `config` function:
  ```lua
  config = function(_, opts)
    local telescope = require("telescope")
    telescope.setup(opts)
    pcall(telescope.load_extension, "fzf")
  end,
  ```
- In `lua/config/dap/init.lua`, load the DAP Telescope extension safely once DAP loads (if Telescope is already loaded) and also add `pcall(telescope.load_extension, "dap")` inside `telescope-nvim.lua`'s `config` so `:Telescope dap ...` works regardless of which plugin loads first.

#### `nvim-tree` Netrw Disable and Fixed Width (`REQ-06`)

- In `lua/plugins/nvim-tree.lua`:
  - Add `init = function()` setting `vim.g.loaded_netrw = 1` and `vim.g.loaded_netrwPlugin = 1`.
  - Add `view = { width = 60 }` inside `opts`.
  - Remove the redundant `config` function (use `opts` directly, deleting the commented highlight lines).
- In `lua/core/keymaps.lua`, simplify `<leader>ee`, `<leader>er`, `<leader>ef` to plain `<cmd>NvimTreeToggle<cr>`, `<cmd>NvimTreeFocus<cr>`, `<cmd>NvimTreeFindFile<cr>` (dropping `:NvimTreeResize 60`).

#### Redundant `vim-commentary` Removal (`REQ-14`)

- Delete `lua/plugins/vim-commentary.lua`. Neovim 0.10+ provides native `gc`, `gcc`, and visual `gc` using Treesitter `commentstring`.

#### `gitgraph.nvim` Colorscheme Persistence (`REQ-15`)

- Extract `local function set_highlights()` inside `lua/plugins/nvim-gitgraph.lua`, call it once in `config`, and register a `ColorScheme` autocmd in `vim.api.nvim_create_augroup("UserGitGraphHighlights", { clear = true })` calling `set_highlights`.

#### `vim-fugitive` Commands (`REQ-17`)

- Expand `cmd` in `lua/plugins/nvim-fugitive.lua` to `{ "Git", "G", "Gdiffsplit", "Gvdiffsplit", "Gread", "Gwrite", "Gedit", "Gclog" }`.

#### `nvim-colorizer` Migration (`REQ-18`)

- Replace `"NvChad/nvim-colorizer.lua"` with the maintained successor `"catgoose/nvim-colorizer.lua"` (keep filename or rename to `nvim-colorizer.lua`).
- Set `user_default_options.names = false` globally, and enable `names = true` only for CSS/SCSS/HTML filetypes (`css`, `scss`, `sass`, `less`, `html`).

### 3.6 DAP and Neotest Integration (`REQ-10`, `REQ-12`)

#### Keymap Prefix Cleanup (`REQ-10`)

Move all four DAP breakpoint keymaps from `<leader>b*` to `<leader>d*`:

| Action | Old Keymap | New Keymap |
| --- | --- | --- |
| Toggle breakpoint | `<leader>b` | `<leader>db` |
| Conditional breakpoint | `<leader>B` | `<leader>dB` |
| Log point | `<leader>bl` | `<leader>dL` |
| Clear all breakpoints | `<leader>br` | `<leader>dC` |

- `<leader>b*` now belongs 100% to Buffer commands (`bn`, `bp`, `bd`, `bD`, `ba`, `bA`, `bo`, `bx`, `bt`, `bh`) with zero prefix wait.
- Note: `<leader>dl` stays `DAP: Re-run last session` (lowercase `l`), so Log Point uses `<leader>dL` (capital `L`).

#### DAP Adapters, `launch.json`, and Neotest (`REQ-12`)

1. **Python DAP (`lua/config/dap/python.lua`)**:
   - Resolve the adapter interpreter from Mason first:
     ```lua
     local mason_debugpy = vim.fn.stdpath("data") .. "/mason/packages/debugpy/venv/bin/python"
     local adapter_python = vim.fn.executable(mason_debugpy) == 1 and mason_debugpy or active_python()
     ```
   - Set `dap.adapters.python = { type = "executable", command = adapter_python, args = { "-m", "debugpy.adapter" } }`.
   - Remove `"--reload"` from the FastAPI uvicorn launch config (replace with `"--no-reload"` or omit it, matching the Flask config).
2. **Adapter aliases and `launch.json` (`lua/config/dap/init.lua`)**:
   - Register adapter aliases after loading language modules:
     ```lua
     dap.adapters.debugpy = dap.adapters.python
     dap.adapters.lldb = dap.adapters.codelldb
     dap.adapters.node = dap.adapters["pwa-node"]
     dap.adapters.chrome = dap.adapters["pwa-chrome"]
     ```
   - Replace deprecated `vscode_ext.load_launchjs(...)` and the `DirChanged` autocmd with `nvim-dap`'s built-in `.vscode/launch.json` support (modern `nvim-dap` reads `.vscode/launch.json` on demand during `dap.continue()`, using `vscode_ext.type_to_filetypes`). Set `vscode_ext.type_to_filetypes` once at init time so `.vscode/launch.json` never duplicates entries on `:cd`.
3. **Visual-mode trigger (`lua/plugins/nvim-dap.lua`)**:
   - Change `{ "<leader>dE", desc = "DAP UI: Eval expression" }` to `{ "<leader>dE", mode = { "n", "v" }, desc = "DAP UI: Eval expression" }`.
4. **Neotest dependency (`lua/plugins/neotest.lua`)**:
   - Call `require("dap")` inside the `<leader>nd` key handler before `require("neotest").run.run({ strategy = "dap" })`. This keeps `nvim-dap` lazy during normal `<leader>nt`/`<leader>nf` test runs and makes sure DAP adapters load before `<leader>nd`.

### 3.7 Tmux, `which-key`, Repository Hygiene, Dependencies, and Docs (`REQ-08`, `REQ-18`, `REQ-19`, `REQ-20`, `REQ-21`, `REQ-22`)

- **`utils/tmux/tmux.conf` (`REQ-08`)**:
  - Fix line 66: `bind h command-prompt -F -p "Link window (session:window):" "link-window -s '%%' -t '#S:'"`.
  - Move `join-pane` off `H` to `bind b` (`bind b command-prompt -p "Bring from session:" "join-pane -h -s '%%'"`) so `C-b H` resizes left again.
  - Remove the two unused `@plugin` lines at the top of `tmux.conf` (TPM setup remains documented in `utils/tmux/README.md`).
  - Update `utils/tmux/README.md` to reflect `C-b H` resizing left, `C-b b` joining panes, and fixed `C-b h`.
- **`which-key` (`REQ-18`)**:
  - Add groups: `{ "<leader>o", group = "Open external" }`, `{ "<leader>K", group = "Diagrams" }`, `{ "<leader>r", group = "Rename / Rust" }`, `{ "<leader>w", group = "Write / Quit" }`.
- **`.gitignore` (`REQ-19`)**:
  - Remove `lazy-lock.json` from `.gitignore` so git ignore rules match the committed-lockfile policy in `README.md`.
- **File cleanup (`REQ-20`)**:
  - Rename `lua/plugins/nvim-blimk-cmp.lua` to `lua/plugins/nvim-blink-cmp.lua` and delete the commented `luasnip` block.
  - Trim `lua/plugins/colorscheme.lua` to the active `arctic.nvim` spec with explicit `lazy = false` (git history preserves all previous themes).
  - Delete untracked `lua/myPlugins/.DS_Store`.
  - Remove unused `prompts.custom` and fix `## **¿Qué implementa este PR*??` -> `## **¿Qué implementa este PR?**` in `lua/plugins/nvim-sidekick.lua`.
- **Documentation sync (`REQ-21`)**:
  - Update `README.md`:
    - Remove all Kulala entries.
    - Replace local `lua/myPlugins/aiswarm.nvim/` paths and broken links (`docs/aiswarm-decisions/...`, `scripts/test-aiswarm.sh`, `specs/SDD_JUPYTER_NOTEBOOKS.md`) with `bjsaenzc/aiswarm.nvim`.
    - Update active colorscheme (`arctic.nvim`), `ltex_plus` filetypes (`tex`/`plaintex`/`bib`, `language = "auto"`), `snacks.picker` / `vim.ui.select` ownership (update comment in `lua/plugins/nvim-snacks.lua` too), updated DAP breakpoint keymaps (`<leader>db/dB/dL/dC`), and updated `floatterm` terminal toggle (`<M-t>`).
    - Add the `## Credits` section crediting `bcampolo/nvim-starter-kit` (`python` branch) and **Nerd Signals** (`@bjcampolo`).

- **Underlying Software Dependencies Sync (`REQ-22`)**:
  A live check on 2026-12-20 shows 14 underlying tools updated or newly versioned since `utils/ide-stack.md` was last recorded (2026-12-08). Update both `README.md` (Requirements table) and `utils/ide-stack.md` (Section 1 version table and reference date `2026-12-20`) with these exact versions:

  | Tool | Previously Documented | Live Version (2026-12-20) | Doc Target & Compatibility Note |
  | --- | --- | --- | --- |
  | `git` | `2.55.0` | `2.56.1` | `utils/ide-stack.md` |
  | `lazygit` | `0.60.0` | `0.68.0` | `utils/ide-stack.md` |
  | `ripgrep` (`rg`) | `15.1.0` | `16.0.0` | `utils/ide-stack.md` (major bump) |
  | `fd` | `10.3.0` | `10.5.2` | `utils/ide-stack.md` |
  | `tmux` | `3.6a` | `3.8a` | `utils/ide-stack.md`, `README.md` (`>= 3.3` still required) |
  | `tree-sitter` CLI | `0.25.10` | `0.27.3` | `utils/ide-stack.md` (`>= 0.25` still required) |
  | `lua` | `5.4.8` | `5.5.1` | `utils/ide-stack.md`, `README.md` (system Lua 5.5.1; Neovim embeds LuaJIT `2.1.1795877850` / Lua 5.1 ABI) |
  | `magick` (ImageMagick) | `7.1.2-8` | `7.1.2-38` | `utils/ide-stack.md` (v7 CLI) |
  | `d2` | `0.9.0` | `0.12.0` | `utils/ide-stack.md`, `README.md` |
  | `uv` | `0.12.18` | `0.14.0` | `utils/ide-stack.md` |
  | `python3` (system) | `3.14.0` | `3.15.3` | `utils/ide-stack.md` (isolated provider venv `~/.venvs/nvim` stays pinned to Python 3.12 via `bootstrap-provider.sh`) |
  | `latexmk` / TeX Live | `4.86a` (TeX Live / MacTeX) | `4.87` (`pdfTeX 1.40.29`, TeX Live 2026 / Homebrew) | `utils/ide-stack.md`, `README.md` |
  | `clang-format` | unversioned Homebrew | `23.1.8` | `utils/ide-stack.md` |
  | GNU `coreutils` (`gtimeout`) | unversioned Homebrew | `9.12` | `utils/ide-stack.md` |
  | `cmake` / `make` | omitted from version table | `cmake 4.5.2` / `GNU Make 3.81` | `utils/ide-stack.md`, `README.md` (used for `telescope-fzf-native` and parser builds) |

  **Confirmed unchanged on 2026-12-20**: `nvim` (`0.12.0-dev-1781+g3afe0c6740`), `jq` (`1.7.1`), `node` (`v26.14.0`), `npm` (`11.21.3`), `mmdc` (`12.2.0`), `git-split-diffs` (`2.3.0`), `rustup` (`1.29.0`), `cargo` (`1.94.0`), `rustc` (`1.94.0`), `go` (`1.26.1`), `zsh` (`5.9`), and Java (still not installed locally).

  **Must be checked on the owner's live shell during `P3-04`** (not visible inside the restricted tool environment): `gh --version`, `claude --version`, `codex --version`, `~/.venvs/nvim/bin/python --version`, `nvm --version`, Ghostty version, and Skim version.

  **Compatibility checks to document**:
  1. Note that Neovim embeds LuaJIT (Lua 5.1 ABI) and `image.nvim` builds `magick` under Lua 5.1 (`hererocks`), so Homebrew `lua 5.5.1` does not conflict with Neovim plugins.
  2. Note that `utils/jupyter/bootstrap-provider.sh` isolates `~/.venvs/nvim` on Python 3.12, so upgrading system Python to `3.15.3` does not break `molten-nvim` or `jupytext`.
  3. Note that `README.md` Requirements table must list current tested versions (for `tmux 3.8a`, `lua 5.5.1`, `latexmk 4.87` / TeX Live 2026, `ripgrep 16.0.0`, `lazygit 0.68.0`, `d2 0.12.0`, `tree-sitter 0.27.3`, `node 26.14.0`, `mmdc 12.2.0`) and link to `utils/ide-stack.md` as the single source of truth for the full version matrix.

---

## 4. Risk Register and Mitigations

| Risk | Likelihood | Impact | Mitigation |
| --- | --- | --- | --- |
| Muscle memory for DAP `<leader>b` / `<leader>B` changes to `<leader>db` / `<leader>dB` | High | Low | Document in `README.md` and `which-key` immediately; `<leader>d` popup lists all four keys. |
| `nvim-dap` `vscode_ext.type_to_filetypes` behaves differently across versions | Medium | Medium | Verify headlessly against installed `nvim-dap` module before handoff; keep `pcall` guards. |
| Switching `nvim-colorizer` fork requires `:Lazy sync` + `:Lazy clean` | Low | Low | Update `lazy-lock.json` cleanly in the task and test headless startup. |
| Changing `floatterm` terminal toggle from `<leader>te` to `<M-t>` may conflict with macOS Option-key settings in Ghostty | Medium | Low | Confirm `macos-option-as-alt` in Ghostty; fallback `<Esc><Esc><leader>te` always works cleanly in normal mode. |

---

## 5. Verification Strategy

Every task in [SDD_PLAN.md](SDD_PLAN.md) must pass automated headless checks plus targeted manual checks:

- **V1 (Startup time)**: `nvim --headless --startuptime /tmp/nvim-startup.log +qa && tail -n1 /tmp/nvim-startup.log`
- **V2 (Plugin counts)**: `nvim --headless "+lua local s=require('lazy').stats(); print(('loaded %d/%d'):format(s.loaded, s.count))" +qa`
- **V3 (Clean boot)**: `nvim --headless "+lua print('OK')" +qa` (must print `OK` with zero errors)
- **V4 (Keymap duplicate check)**: Check normal-mode keymaps for duplicate `lhs` or prefix collisions on `<leader>b`.
- **V5 (Lockfile ignore gate)**: `git check-ignore -q lazy-lock.json; echo "exit=$?"` (expect `exit=1`).
- **V6 (Pattern removal gate)**: `grep -rn "<PATTERN>" lua/ ftplugin/ init.lua; echo "exit=$?"` (expect `exit=1`).
- **V7 (Syntax/module load gate)**: `nvim --headless "+lua assert(loadfile('<FILE>'))" +qa`.
