# Neovim Codebase Analysis

This document gives a technical analysis of this Neovim configuration.
It uses ASD-STE100 (Simplified Technical English).

---

## 1. Codebase Overview

This repository configures Neovim (version 0.11 or higher) as a full IDE.
It runs inside Ghostty and tmux, and it uses `lazy.nvim` to manage plugins.

| Area | Path | Count / Scope |
| --- | --- | --- |
| Entry point | [init.lua](init.lua) | 33 lines |
| Core modules | [lua/core/](lua/core/) | 3 files (`options.lua`, `keymaps.lua`, `autocmds.lua`) |
| Filetype scripts | [ftplugin/](ftplugin/) | 3 files (`java.lua`, `markdown.lua`, `tex.lua`) |
| Shared plugin logic | [lua/config/](lua/config/) | 6 files (dashboard and 5 DAP modules) |
| Plugin specs | [lua/plugins/](lua/plugins/) | 46 files (69 entries in `lazy-lock.json`) |
| Local custom plugins | [lua/myPlugins/](lua/myPlugins/) | 3 plugins (`floatterm`, `openexternal`, `notebook`) |
| External custom plugin | [lua/plugins/nvim-aiswarm.lua](lua/plugins/nvim-aiswarm.lua) | `bjsaenzc/aiswarm.nvim` |
| System guides and scripts | [utils/](utils/) | tmux config, Jupyter script, stack guides |

The setup supports Python, Go, C/C++, Rust, Java, JavaScript/TypeScript, Lua, Markdown, LaTeX, and Jupyter notebooks.
It also includes Git tools, DAP debugging, unit test runners, a REST client, and AI tools.

---

## 2. What Was Done Right

### 2.1 Clean Startup Order

- [init.lua](init.lua) stays short and clear at 33 lines.
- It sets `mapleader` (`<Space>`) and `maplocalleader` (`,`) before `lazy.nvim` starts.
- It loads [lua/core/options.lua](lua/core/options.lua) before plugins, so startup plugins see final option values.
- `lazy.nvim` loads all spec files in [lua/plugins/](lua/plugins/) automatically.

### 2.2 Use of Modern Neovim 0.11+ APIs

- [lua/plugins/nvim-lspconfig.lua](lua/plugins/nvim-lspconfig.lua) uses the native `vim.lsp.config()` API instead of old `lspconfig` setup calls.
- It sets `vim.o.winborder = "rounded"` globally instead of patching float functions.
- [lua/core/autocmds.lua](lua/core/autocmds.lua) uses `vim.diagnostic.jump()` instead of deprecated diagnostic jump calls.
- [lua/plugins/nvim-treesitter.lua](lua/plugins/nvim-treesitter.lua) uses the `main` branch with `vim.treesitter.start()` and `v:lua.vim.treesitter.foldexpr()`.
- [lua/plugins/nvim-blimk-cmp.lua](lua/plugins/nvim-blimk-cmp.lua) uses `blink.cmp` for fast completion, signature help, and command-line completion.
- [lua/plugins/dropbar.lua](lua/plugins/dropbar.lua) replaces the unmaintained `barbecue.nvim` plugin.
- Python LSP uses `basedpyright` and `ruff` instead of the older `pylsp` stack.

### 2.3 Careful Lazy Loading and Startup Speed

- Most plugins load on demand through `keys`, `cmd`, `ft`, `VeryLazy`, or custom events.
- [lua/plugins/lualine-nvim.lua](lua/plugins/lualine-nvim.lua#L19-L26) checks `package.loaded["aiswarm"]` directly.
  Statusline redraws never force `aiswarm` to load.
- [lua/config/snacks-dashboard.lua](lua/config/snacks-dashboard.lua#L123-L127) checks `package.loaded["nvim-tree.api"]` directly for the same reason.
- [lua/plugins/nvim-image.lua](lua/plugins/nvim-image.lua) and [lua/plugins/nvim-diagram.lua](lua/plugins/nvim-diagram.lua) load only on `ft = "markdown"`.
  This keeps terminal image checks out of startup time.

### 2.4 Strong Local Custom Plugins

- [lua/myPlugins/notebook/](lua/myPlugins/notebook/) connects `jupytext.nvim`, `molten-nvim`, `quarto-nvim`, `otter.nvim`, and `conform.nvim` cleanly.
  It uses one buffer flag (`vim.b.notebook`) and one custom event (`User NotebookOpen`).
- [utils/jupyter/bootstrap-provider.sh](utils/jupyter/bootstrap-provider.sh) builds an isolated Python provider in `~/.venvs/nvim`.
  Broken project virtual environments cannot break Neovim.
- [lua/myPlugins/openexternal/lua/openexternal.lua](lua/myPlugins/openexternal/lua/openexternal.lua) uses async `vim.system` calls.
  It supports five file explorers and finds compiled PDF files automatically.
- [lua/plugins/nvim-diagram.lua](lua/plugins/nvim-diagram.lua#L5-L20) hashes renderer options into cache keys.
  Changes to scale, size, or theme clear old cached images automatically.

### 2.5 Clear Boundaries Between Tools

- [lua/plugins/nvim-dap.lua](lua/plugins/nvim-dap.lua) keeps plugin specs separate from runtime DAP code in [lua/config/dap/](lua/config/dap/).
- [lua/config/snacks-dashboard.lua](lua/config/snacks-dashboard.lua) keeps dashboard layout separate from [lua/plugins/nvim-snacks.lua](lua/plugins/nvim-snacks.lua).
- [ftplugin/java.lua](ftplugin/java.lua) hashes each project path to create an isolated `jdtls` workspace folder.
- LaTeX tools have clear roles.
  VimTeX owns syntax and build, Treesitter skips `latex` and `bibtex`, `texlab` owns LSP with build-on-save off, and `conform` owns `latexindent`.
- Buffer-local keymaps attach only where needed (`LspAttach`, `gitsigns`, `ftplugin/tex.lua`, `ftplugin/markdown.lua`, and `notebook/keymaps.lua`).
- Almost every keymap has a `desc` label for `which-key`.

### 2.6 Clear Environment Documentation

- [README.md](README.md), [utils/ide-stack.md](utils/ide-stack.md), [utils/shell.md](utils/shell.md), [utils/tmux/README.md](utils/tmux/README.md), and [utils/jupyter/README.md](utils/jupyter/README.md) record exact tool versions and setup steps.
- Comments explain each special setting, such as `vimtex_version_check = 0`, synchronous `jupytext` writes, and skipping `--all` in `gitgraph`.
- Important plugins pin versions (`blink.cmp` `1.*`, `rustaceanvim` `^6`, `molten-nvim` `^1.0.0`).
  `kulala.nvim` also pinned commit `6656c9d` as a temporary stopgap, but it now needs full removal (see Section 3.2 and Section 4).

---

## 3. Where There Is Space for Improvement

### 3.1 Functional Bugs

| Severity | Location | Problem |
| --- | --- | --- |
| High | [lua/core/keymaps.lua](lua/core/keymaps.lua#L31-L58) | `<leader>ts` asks for a target tab number, checks it, and closes the current tab. It never switches to the target tab before `vsplit`. |
| High | [lua/myPlugins/floatterm/lua/floatterm.lua](lua/myPlugins/floatterm/lua/floatterm.lua#L81-L86) | `<leader>te` (`<Space>te`) binds in terminal mode (`"t"`) globally. Every spacebar press in any Neovim terminal waits 300 ms (`timeoutlen`) before the character reaches the shell. |
| High | [lua/plugins/nvim-lspconfig.lua](lua/plugins/nvim-lspconfig.lua#L242-L251) | The `ltex_plus` table sets `ltex = { language = "en-US", "es" }`. This mixes a named key and an array item (`[1] = "es"`), which is not valid for `ltex_plus`. |
| High | [lua/plugins/telescope-nvim.lua](lua/plugins/telescope-nvim.lua#L43-L52) | `telescope-fzf-native.nvim` builds with `make`, but no code calls `require("telescope").load_extension("fzf")`. The native sorter never runs. |
| High | [lua/plugins/nvim-dap.lua](lua/plugins/nvim-dap.lua#L40) | `telescope-dap.nvim` is installed, but no code calls `require("telescope").load_extension("dap")`. |
| High | [lua/plugins/nvim-tree.lua](lua/plugins/nvim-tree.lua#L20-L23) | `vim.g.loaded_netrw = 1` runs inside `config` on a lazy-loaded plugin. Because `config` runs after startup, `netrw` already loads before `nvim-tree`. |
| Medium | [lua/core/keymaps.lua](lua/core/keymaps.lua#L16-L24) | `<leader>bo` deletes every buffer without checking `buflisted` or using `pcall`. A modified or special buffer throws an error and stops the loop. |
| Medium | [lua/myPlugins/floatterm/lua/floatterm.lua](lua/myPlugins/floatterm/lua/floatterm.lua#L58-L68) | When a shell exits inside `floatterm`, the buffer keeps `buftype == "terminal"`. Reopening `floatterm` shows a dead terminal instead of starting a new shell. |
| Medium | [lua/myPlugins/notebook/lua/notebook/kernel.lua](lua/myPlugins/notebook/lua/notebook/kernel.lua#L161-L174) | In `auto_init(buf)`, the timer calls `M.initialized()` without switching to `buf`. If you change buffers during kernel startup, the check inspects the wrong buffer. |
| Medium | [lua/plugins/nvim-diagram.lua](lua/plugins/nvim-diagram.lua#L142-L154) | The `<leader>KO` timer polls every 100 ms with no retry limit. A hung render job leaves the timer active forever. |
| Medium | [utils/tmux/tmux.conf](utils/tmux/tmux.conf#L54-L66) | Line 66 (`bind h`) misses a closing single quote after `%%`, so the command fails. Line 65 (`bind H`) overwrites line 54 (`resize-pane -L 5`). |

### 3.2 Plugin Integration and Runtime Conflicts

- **License requirement in `kulala.nvim`**: [lua/plugins/kulala-nvim.lua](lua/plugins/kulala-nvim.lua#L1-L7) pins `v5.3.4` (`6656c9d`) because newer releases need the separate `kulala-core` binary and a paid license token. Staying on a frozen commit blocks future fixes and updates, so you must remove `kulala.nvim` from this setup.
- **Double formatting on Rust files**: [lua/plugins/nvim-rustaceanvim.lua](lua/plugins/nvim-rustaceanvim.lua#L31-L46) formats Rust on `BufWritePre`. [lua/plugins/conform-nvim.lua](lua/plugins/conform-nvim.lua#L39-L50) also formats all files except Go and notebooks via `lsp_format = "fallback"`. Saving a `.rs` file formats it twice.
- **Unordered JS/TS save hooks**: [lua/plugins/nvim-lspconfig.lua](lua/plugins/nvim-lspconfig.lua#L183-L201) runs synchronous ESLint fix-all on `BufWritePre`. `conform.nvim` also runs Prettier on `BufWritePre`, so execution order is not guaranteed.
- **Missing DAP adapter aliases and old API**: [lua/config/dap/init.lua](lua/config/dap/init.lua#L147-L187) maps VS Code types `debugpy`, `lldb`, `node`, and `chrome` to filetypes, but registers no adapters under those names. It also calls deprecated `load_launchjs` on every `DirChanged`, which can add duplicate entries.
- **Python DAP ignores Mason `debugpy`**: [lua/plugins/mason-tool-installer.lua](lua/plugins/mason-tool-installer.lua#L13) installs `debugpy`, but [lua/config/dap/python.lua](lua/config/dap/python.lua#L13-L20) calls bare `python -m debugpy.adapter`. That fails when the active shell has no `python` or no `debugpy`. Also, the FastAPI config passes `--reload`, which spawns a child process that breaks DAP attachment.
- **Neotest DAP dependency gap**: [lua/plugins/neotest.lua](lua/plugins/neotest.lua#L16) runs `<leader>nd` with `strategy = "dap"`, but does not list `mfussenegger/nvim-dap` as a dependency. Running `<leader>nd` before any DAP keymap fails to load the DAP adapters.
- **Visual-mode DAP trigger gap**: [lua/plugins/nvim-dap.lua](lua/plugins/nvim-dap.lua#L27) lists `<leader>dE` only in normal mode. Visual-mode `<leader>dE` does not lazy-load `nvim-dap`.
- **Java LSP missing capabilities**: [ftplugin/java.lua](ftplugin/java.lua#L20-L28) calls `jdtls.start_or_attach` without `capabilities = require("blink.cmp").get_lsp_capabilities()`. It also does not check if `mason/bin/jdtls` exists on disk.
- **Terminal-to-tmux navigation gap**: [lua/core/autocmds.lua](lua/core/autocmds.lua#L12-L16) maps `<C-h/j/k/l>` in terminal mode to `<C-w>h/j/k/l`. Those keys move between Neovim splits, but cannot move into adjacent tmux panes.
- **Redundant plugin and duplicate setups**:
  - [lua/plugins/vim-commentary.lua](lua/plugins/vim-commentary.lua) duplicates native Neovim 0.10+ `gc`/`gcc` commenting.
  - `mason.setup()` runs twice: once via `opts = {}` in [lua/plugins/nvim-mason.lua](lua/plugins/nvim-mason.lua) and again in [lua/plugins/nvim-lspconfig.lua](lua/plugins/nvim-lspconfig.lua#L18).
  - `basedpyright` and `ruff` appear in both `mason-lspconfig` and `mason-tool-installer`.
  - `vim.diagnostic.config()` runs in both [lua/core/options.lua](lua/core/options.lua#L48-L50) and [lua/plugins/nvim-lspconfig.lua](lua/plugins/nvim-lspconfig.lua#L254-L271).
  - [lua/plugins/nvim-lspconfig.lua](lua/plugins/nvim-lspconfig.lua#L6) uses the old `williamboman/mason-lspconfig.nvim` path instead of `mason-org/mason-lspconfig.nvim`.
- **Missing autocommand groups**: `TermOpen` in [lua/core/autocmds.lua](lua/core/autocmds.lua#L8) and Go/ESLint `BufWritePre` in [lua/plugins/nvim-lspconfig.lua](lua/plugins/nvim-lspconfig.lua#L113-L201) have no `augroup`.
- **Colorscheme reset loss in `gitgraph`**: [lua/plugins/nvim-gitgraph.lua](lua/plugins/nvim-gitgraph.lua#L59-L74) sets highlight links only once in `config`. Changing the colorscheme at runtime removes those links.
- **Missing Treesitter parsers**: [lua/plugins/nvim-treesitter.lua](lua/plugins/nvim-treesitter.lua#L11-L34) does not include `cpp` or `xml`, but the setup configures C++ and XML (`lemminx`). (Add `http` only if you install another REST client.)
- **Markdown count motions broken**: [ftplugin/markdown.lua](ftplugin/markdown.lua#L7-L8) always maps `j` to `gj`, which breaks count motions like `5j`.
- **Noisy color highlighting and archived fork**: [lua/plugins/nvchad-nvim-colorizer.lua](lua/plugins/nvchad-nvim-colorizer.lua) sets `names = true` on all filetypes (`"*"`). This highlights ordinary color words in code and text. It also points to the archived `NvChad/nvim-colorizer.lua` repository.
- **Missing Fugitive lazy-load commands**: [lua/plugins/nvim-fugitive.lua](lua/plugins/nvim-fugitive.lua#L5) lists only `cmd = { "Git" }`. It does not include `:G`, `:Gdiffsplit`, `:Gvdiffsplit`, `:Gread`, or `:Gwrite`.
- **Rustaceanvim setup timing**: [lua/plugins/nvim-rustaceanvim.lua](lua/plugins/nvim-rustaceanvim.lua#L7) sets `vim.g.rustaceanvim` inside `config` instead of `init`. This can race when you open a `.rs` file directly from the command line.

### 3.3 Keymap Design and Discoverability

- **`<leader>b` prefix collision**: [lua/config/dap/init.lua](lua/config/dap/init.lua#L102) binds `<leader>b` directly to `DAP: Toggle Breakpoint`. At the same time, [lua/core/keymaps.lua](lua/core/keymaps.lua#L10-L30) and DAP bind 12 two-key mappings under `<leader>b*` (`bn`, `bp`, `bd`, `bl`, `br`, `bh`, and others). Pressing `<leader>b` triggers a 300 ms wait and mixes Buffers with Breakpoints.
- **Global Kulala keymaps**: Nine `<leader>R*` mappings live globally in [lua/core/keymaps.lua](lua/core/keymaps.lua#L99-L119). Remove all nine mappings when you remove `kulala.nvim`.
- **Missing `which-key` group labels**: [lua/plugins/which-key.lua](lua/plugins/which-key.lua) does not define groups for `<leader>o` (open external), `<leader>K` (diagrams), `<leader>r` (rename / Rust), or `<leader>w` (save / quit).
- **Misplaced prefixes**: `<leader>sb` (BibTeX) sits under `<leader>s` (Splits). `<leader>te` (FloatTerm) and `<leader>tr` (LSP document symbols) sit under `<leader>t` (Tabs).
- **NvimTree resize workaround**: [lua/core/keymaps.lua](lua/core/keymaps.lua#L88-L90) runs `:NvimTreeResize 60` after `:NvimTreeToggle`, so it runs resize even when you close the tree.

### 3.4 Repository Hygiene and Documentation Drift

- **`.gitignore` conflict with `lazy-lock.json`**: [.gitignore](.gitignore#L13) lists `lazy-lock.json`, but git tracks `lazy-lock.json` and [README.md](README.md#L54) says it is committed.
- **`README.md` is out of date in four areas**:
  1. It describes `aiswarm.nvim` as a local plugin in `lua/myPlugins/aiswarm.nvim/` and links to files that do not exist (`docs/aiswarm-decisions/...`, `scripts/test-aiswarm.sh`, `specs/SDD_JUPYTER_NOTEBOOKS.md`). [lua/plugins/nvim-aiswarm.lua](lua/plugins/nvim-aiswarm.lua) now installs `bjsaenzc/aiswarm.nvim` from GitHub.
  2. It says `carbonfox` is active, but [lua/plugins/colorscheme.lua](lua/plugins/colorscheme.lua#L248-L258) currently activates `arctic.nvim`.
  3. It says `ltex_plus` checks `markdown`, but `markdown` is commented out in [lua/plugins/nvim-lspconfig.lua](lua/plugins/nvim-lspconfig.lua#L245).
  4. Both [README.md](README.md#L127) and [lua/plugins/nvim-snacks.lua](lua/plugins/nvim-snacks.lua#L18-L20) say Telescope owns `vim.ui.select`, but `picker = { enabled = true }` lets `snacks.nvim` take over `vim.ui.select`.
- **Naming, dead code, and stray files**:
  - Filename typo: [lua/plugins/nvim-blimk-cmp.lua](lua/plugins/nvim-blimk-cmp.lua) (`blimk` instead of `blink`).
  - [lua/plugins/colorscheme.lua](lua/plugins/colorscheme.lua) keeps about 248 lines of commented-out themes (plus a `colorbind` typo).
  - An untracked `lua/myPlugins/.DS_Store` file sits on disk.
  - [lua/plugins/nvim-sidekick.lua](lua/plugins/nvim-sidekick.lua#L20-L24) keeps an unused `prompts.custom` example and a markdown typo (`**¿Qué implementa este PR*??`).
  - [lua/myPlugins/openexternal/lua/openexternal.lua](lua/myPlugins/openexternal/lua/openexternal.lua#L5) still shows `require("user.external").setup()` in its top comment.
  - [utils/tmux/tmux.conf](utils/tmux/tmux.conf#L3-L4) lists two TPM `@plugin` lines without a TPM `run` line.

---

## 4. What I Would Change

### Priority 1 — Fix Bugs and Remove `kulala.nvim` First

1. **Remove `kulala.nvim` completely** (because newer releases need a license).
   - Delete [lua/plugins/kulala-nvim.lua](lua/plugins/kulala-nvim.lua).
   - Remove all nine `<leader>R*` keymaps from [lua/core/keymaps.lua](lua/core/keymaps.lua#L99-L119).
   - Remove `{ "<leader>R", group = "REST (kulala)" }` from [lua/plugins/which-key.lua](lua/plugins/which-key.lua#L25).
   - Remove all `kulala.nvim` entries from [README.md](README.md) (overview, Plugin Catalog, Keymaps Reference, and Nuances & Gotchas).
   - Run `:Lazy clean` and update `lazy-lock.json`.
   - If you still need a REST client in Neovim, use an open-source option such as `rest.nvim` or `hurl.nvim`, or run `curl` in a terminal.
2. **Fix `<leader>ts` tab switching** in [lua/core/keymaps.lua](lua/core/keymaps.lua#L31-L58).
   Save the current tab index before `tabclose`, adjust `target` if `target > current_tab`, run `vim.cmd("tabnext " .. target)`, and then open `vsplit`.
3. **Remove `<Space>te` from terminal mode** in [lua/myPlugins/floatterm/lua/floatterm.lua](lua/myPlugins/floatterm/lua/floatterm.lua#L82).
   Use a non-leader key in terminal mode (such as `<M-t>`), or bind `<leader>te` in normal mode only.
   Check `vim.fn.jobwait({ vim.bo[state.buf].channel }, 0)[1] ~= -1` so `floatterm` starts a new shell after `exit`.
4. **Fix `ltex_plus` language setting** in [lua/plugins/nvim-lspconfig.lua](lua/plugins/nvim-lspconfig.lua#L246-L249).
   Set `ltex = { language = "en-US" }` (or `"auto"` for English and Spanish detection).
5. **Load `telescope-fzf-native` and `telescope-dap`** in [lua/plugins/telescope-nvim.lua](lua/plugins/telescope-nvim.lua).
   Add a `config` function that calls `telescope.setup(opts)` and `pcall(telescope.load_extension, "fzf")`.
   Load `dap` when you need `:Telescope dap`.
6. **Move `netrw` disable flags to `init`** in [lua/plugins/nvim-tree.lua](lua/plugins/nvim-tree.lua#L20-L23).
   Set `vim.g.loaded_netrw = 1` and `vim.g.loaded_netrwPlugin = 1` in `init = function()`.
   Set `view = { width = 60 }` in `opts`, and remove `:NvimTreeResize 60` from [lua/core/keymaps.lua](lua/core/keymaps.lua#L88-L90).
7. **Make `<leader>bo` safe** in [lua/core/keymaps.lua](lua/core/keymaps.lua#L16-L24).
   Check `vim.bo[buf].buflisted` and `not vim.bo[buf].modified`, and wrap `vim.api.nvim_buf_delete` in `pcall`.
8. **Fix `utils/tmux/tmux.conf`** ([utils/tmux/tmux.conf](utils/tmux/tmux.conf#L54-L66)).
   Add the missing single quote in `bind h`.
   Move `join-pane` off `H` so `C-b H` resizes left again, and remove the unused `@plugin` lines unless you install TPM.
9. **Fix async checks in `notebook` and `nvim-diagram`**.
   Wrap `M.initialized()` in `vim.api.nvim_buf_call(buf, ...)` in [lua/myPlugins/notebook/lua/notebook/kernel.lua](lua/myPlugins/notebook/lua/notebook/kernel.lua#L161-L174).
   Add a retry limit (such as 300 tries / 30 seconds) to the timer in [lua/plugins/nvim-diagram.lua](lua/plugins/nvim-diagram.lua#L142-L154).

### Priority 2 — Fix Plugin and Keymap Architecture

1. **Fix the `<leader>b` collision**.
   Move all DAP breakpoint maps under `<leader>d*` (`<leader>db` toggle, `<leader>dB` conditional, `<leader>dL` log point, `<leader>dC` clear all).
   Keep `<leader>b*` strictly for buffers.
2. **Stop Rust double formatting**.
   Remove the `RustFormatting` `BufWritePre` autocmd from [lua/plugins/nvim-rustaceanvim.lua](lua/plugins/nvim-rustaceanvim.lua#L31-L46), or skip `rust` inside `conform.nvim`'s `format_on_save`.
   Move `vim.g.rustaceanvim = ...` into `init = function()`.
3. **Fix DAP adapter setup**.
   - Point Python DAP in [lua/config/dap/python.lua](lua/config/dap/python.lua#L14-L20) to Mason's `debugpy` venv (`stdpath("data") .. "/mason/packages/debugpy/venv/bin/python"`), while keeping `pythonPath = active_python` for the target script.
   - Remove `--reload` from the FastAPI uvicorn launch config.
   - Add adapter aliases (`debugpy`, `lldb`, `node`, `chrome`) or replace deprecated `load_launchjs`.
   - Add `mode = { "n", "v" }` to `<leader>dE` in [lua/plugins/nvim-dap.lua](lua/plugins/nvim-dap.lua#L27), and add `"mfussenegger/nvim-dap"` to `neotest` dependencies.
4. **Pass `blink.cmp` capabilities to `jdtls`** in [ftplugin/java.lua](ftplugin/java.lua).
   Check that `mason/bin/jdtls` is executable before `start_or_attach`, and pass `capabilities = require("blink.cmp").get_lsp_capabilities()`.
5. **Remove `vim-commentary.lua`**.
   Delete [lua/plugins/vim-commentary.lua](lua/plugins/vim-commentary.lua) and use Neovim's built-in `gc` and `gcc`.
6. **Add `augroup` wrappers and `ColorScheme` persistence**.
   Add `augroup` with `{ clear = true }` to `TermOpen` and Go/ESLint `BufWritePre`.
   Wrap `gitgraph` highlight links in a `ColorScheme` autocommand.
7. **Fix minor usability gaps**.
   - Change [ftplugin/markdown.lua](ftplugin/markdown.lua#L7-L8) to `v:count == 0 ? "gj" : "j"` (`expr = true`).
   - Make terminal `<C-h/j/k/l>` call `<cmd>TmuxNavigate...<cr>` so terminal splits cross into tmux panes.
   - Add `cpp` and `xml` to `ensure_installed` in [lua/plugins/nvim-treesitter.lua](lua/plugins/nvim-treesitter.lua).
   - Add missing `which-key` groups (`<leader>o`, `<leader>K`, `<leader>r`, `<leader>w`), and add `:G`, `:Gdiffsplit`, and `:Gvdiffsplit` to `vim-fugitive.lua`.
   - Remove duplicate `require("mason").setup()`, duplicate `vim.diagnostic.config()`, and duplicate `basedpyright`/`ruff` entries.
   - Update `williamboman/mason-lspconfig.nvim` to `mason-org/mason-lspconfig.nvim`.
   - Lazy-load `floatterm` (on `cmd` / `keys`) and `openexternal` (on `VeryLazy`).
   - Switch `nvim-colorizer` to `catgoose/nvim-colorizer.lua` and set `names = false` outside CSS/HTML files.

### Priority 3 — Clean Up Repository and Sync Docs

1. **Fix `.gitignore` vs `lazy-lock.json`**.
   Choose one rule: remove `lazy-lock.json` from [.gitignore](.gitignore) (recommended for reproducible installs), or untrack it with `git rm --cached lazy-lock.json` and update [README.md](README.md).
2. **Rename and clean up old files**.
   - Rename `lua/plugins/nvim-blimk-cmp.lua` to `lua/plugins/nvim-blink-cmp.lua`.
   - Delete commented-out theme blocks from [lua/plugins/colorscheme.lua](lua/plugins/colorscheme.lua) (git history keeps all old themes).
   - Delete `lua/myPlugins/.DS_Store`.
   - Remove `prompts.custom` and fix the Spanish heading typo in [lua/plugins/nvim-sidekick.lua](lua/plugins/nvim-sidekick.lua).
   - Update the old `user.external` docstring in [lua/myPlugins/openexternal/lua/openexternal.lua](lua/myPlugins/openexternal/lua/openexternal.lua).
3. **Update `README.md` to match the code**.
   Point `aiswarm` to `bjsaenzc/aiswarm.nvim`, remove broken links to moved docs, match the active colorscheme (`arctic` vs `carbonfox`), and match `ltex_plus` and `snacks.picker` notes with the real config.

---

## 5. Original YouTube Setup Attribution

Your first commit (`f2fccd4`, *"feat: Nvim Custom Config - Initial Commit - Stable version with PyLSP"*) comes directly from:

- **GitHub Repository**: [https://github.com/bcampolo/nvim-starter-kit](https://github.com/bcampolo/nvim-starter-kit)
- **Python Branch**: [https://github.com/bcampolo/nvim-starter-kit/tree/python](https://github.com/bcampolo/nvim-starter-kit/tree/python)
- **Creator Handle**: `bcampolo`
- **YouTube Channel**: **Nerd Signals** ([https://www.youtube.com/@bjcampolo](https://www.youtube.com/@bjcampolo))
- **YouTube Videos**: *Neovim Starter Kit* ([https://www.youtube.com/watch?v=33NLeHvFKxU](https://www.youtube.com/watch?v=33NLeHvFKxU)) and *Neovim Starter Kit for Python*

### Matching Evidence from Commit `f2fccd4`

1. **Same directory layout**: `init.lua`, `ftplugin/markdown.lua`, `lua/core/options.lua`, `lua/core/keymaps.lua`, and one-file-per-plugin specs in `lua/plugins/`.
2. **Same comments in `init.lua`**: `-- Initialize lazy with dynamic loading of anything in the plugins directory` and `-- These modules are not loaded by lazy`.
3. **Same starter plugins and URL comments**: `barbecue-nvim.lua`, `git-blame-nvim.lua`, `indent-blank-line.lua`, `vim-commentary.lua`, `vim-tmux-navigator.lua`, and `colorscheme.lua` with the custom Kanagawa palette (`sumiInk0 = "#161616"`, `waveBlue1 = "#322C47"`, `fujiWhite = "#F9E7C0"`).
4. **Same starter keymaps**: `<leader>wq/qq/ww`, `<leader>sv/sh/se/sx/sj/sk/sl`, `<leader>cc/cj/ck/cn/cp`, `<leader>qo/qf/qn/qp/ql/qc`, `<leader>sm` (`MaximizerToggle`), `<leader>ee/er/ef`, Telescope `<leader>ff..ft`, Harpoon `<leader>ha/hh/h1..h9`, and `<leader>xr` (`VrcQuery()`).
5. **Same Python-branch LSP servers**: `lua_ls`, `pylsp`, `gopls`, `lemminx`, `marksman`, and `quick_lint_js`.

### Suggested Credit Block for `README.md`

```markdown
## Credits

This configuration started from [bcampolo/nvim-starter-kit](https://github.com/bcampolo/nvim-starter-kit)
(the [`python` branch](https://github.com/bcampolo/nvim-starter-kit/tree/python))
by `bcampolo` ([Nerd Signals on YouTube](https://www.youtube.com/@bjcampolo)).
```
