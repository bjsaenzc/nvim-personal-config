# SDD Implementation Plan — Neovim Codebase Hardening & Kulala Removal

> Spec-Driven Development plan derived from [SDD_TECH_SPEC.md](SDD_TECH_SPEC.md) and [CODEBASE_ANALYSIS.md](CODEBASE_ANALYSIS.md).
> Every task is atomic (one concern, one commit) and verifiable (explicit acceptance criteria).
> This document uses ASD-STE100 (Simplified Technical English).

---

## 1. Conventions

- **Git policy (overriding rule)**: **All git write operations — staging, committing, branching, merging, pushing, and PR creation — are performed by the repo owner personally.** Tasks in this plan only change working-tree files. When a task finishes, stop, report changed files and the suggested commit message, and wait for the owner to commit.
- **Task IDs**: `P<phase>-<nn>` (example: `P1-01`).
- **Traceability**: Each task lists its `REQ-*` ID from [SDD_TECH_SPEC.md](SDD_TECH_SPEC.md) and its section in [CODEBASE_ANALYSIS.md](CODEBASE_ANALYSIS.md).
- **Atomicity rule**: One task equals one working-tree change set sized for one commit. Do not mix tasks from different phases in one change set.
- **Definition of Done (every task)**:
  1. All Acceptance Criteria (`AC`) pass.
  2. `V3` (clean headless boot) prints `OK` with exit code `0`.
  3. No new `:checkhealth` errors appear compared to baseline.
  4. When plugins are added, removed, or swapped, run `:Lazy sync` / `:Lazy clean` so `lazy-lock.json` stays current in the working tree.
  5. Report touched files and suggested commit message to the owner.
- **AC types**:
  - `[auto]` = runnable shell or headless Neovim command with expected output.
  - `[manual]` = short in-editor check with exact keys or commands.
  - `[owner]` = verifiable after the owner runs the git step.
- **Branch / PR strategy** (executed by the owner):
  - **Phase 1**: Current branch `feat/Kulala_deprecation` (for `P1-01`), then branch `fix/codebase-bugs` for `P1-02`..`P1-09` (or one combined Phase 1 PR).
  - **Phase 2**: Branch `refactor/plugin-and-keymap-architecture`, one commit per task.
  - **Phase 3**: Branch `chore/repo-hygiene-and-docs`, one commit per task.

### 1.1 Verification Toolkit

Run `V1` and `V2` once before `P1-01` and record the numbers in the Progress Log (Section 6).

```sh
# V1 — Cold startup time (run 3x, take median)
nvim --headless --startuptime /tmp/nvim-startup.log +qa && tail -n1 /tmp/nvim-startup.log

# V2 — Startup plugin count (loaded / total)
nvim --headless "+lua local s=require('lazy').stats(); print(('loaded %d/%d'):format(s.loaded, s.count))" +qa

# V3 — Clean headless boot (expect "OK" and exit=0)
nvim --headless "+lua print('OK')" +qa

# V4 — Duplicate normal-mode keymaps (expect empty output)
nvim --headless "+lua local seen,dup={},{} for _,m in ipairs(vim.api.nvim_get_keymap('n')) do if seen[m.lhs] then dup[#dup+1]=m.lhs end seen[m.lhs]=true end print(table.concat(dup,'\n'))" +qa

# V5 — Lockfile ignore check (expect exit=1 = NOT ignored)
git check-ignore -q lazy-lock.json; echo "exit=$?"

# V6 — Pattern removal gate (expect exit=1 = zero matches)
grep -rn "<PATTERN>" lua/ ftplugin/ init.lua; echo "exit=$?"

# V7 — Lua syntax check for a modified file (expect exit=0)
nvim --headless "+lua assert(loadfile('<FILE>'))" +qa
```

---

## 2. Phase 1 — Critical Bug Fixes & Kulala Removal

Goal: Remove `kulala.nvim` cleanly and fix all 11 functional bugs.

### P1-01 · Remove `kulala.nvim` — `REQ-01`

**Files**: `lua/plugins/kulala-nvim.lua` (delete), `lua/core/keymaps.lua`, `lua/plugins/which-key.lua`, `README.md`, `lazy-lock.json`
**Spec**:
1. Delete `lua/plugins/kulala-nvim.lua`.
2. Remove the nine `<leader>R*` mappings and their comment block from `lua/core/keymaps.lua`.
3. Remove `{ "<leader>R", group = "REST (kulala)" }` from `lua/plugins/which-key.lua`.
4. Remove all Kulala references from `README.md` (overview, Plugin Catalog, Keymaps Reference, Nuances & Gotchas).
5. Run `nvim --headless "+Lazy! clean" +qa` so `kulala.nvim` is removed from disk and `lazy-lock.json`.

**AC**:
- `[auto]` V6 with pattern `kulala` returns `exit=1`.
- `[auto]` `grep -i "kulala" README.md; echo "exit=$?"` returns `exit=1`.
- `[auto]` V3 prints `OK`.
- `[manual]` Press `<Space>` and pause: `<leader>R` does not appear in `which-key`.

**Suggested commit**: `feat(P1-01): remove kulala.nvim due to license requirement`

---

### P1-02 · Fix `<leader>ts` tab move — `REQ-02`

**Files**: `lua/core/keymaps.lua`
**Spec**:
1. Capture `local current_tab = vim.fn.tabpagenr()` before `tabclose`.
2. Reject `target == current_tab` with `vim.notify("Already in tab " .. target, vim.log.levels.INFO)`.
3. After `vim.cmd("tabclose")`, compute `local dest = target > current_tab and (target - 1) or target`.
4. Run `vim.cmd("tabnext " .. dest)` before `vim.cmd("vsplit")` and `vim.api.nvim_set_current_buf(bufnr)`.

**AC**:
- `[auto]` V7 on `lua/core/keymaps.lua` passes.
- `[auto]` `grep -n "tabnext" lua/core/keymaps.lua` shows the switch call.
- `[manual]` Open 3 tabs (`A`, `B`, `C`). From tab 1 (`A`), press `<leader>ts` and enter `3`. Tab `A` closes and opens as a vertical split inside tab `C`. Repeat from tab 3 moving to tab 1.

**Suggested commit**: `fix(P1-02): switch to target tab before vsplit in <leader>ts`

---

### P1-03 · Fix `floatterm` spacebar lag, shell exit recovery, and lazy-loading — `REQ-03`

**Files**: `lua/myPlugins/floatterm/lua/floatterm.lua`, `lua/plugins/floatterm.lua`
**Spec**:
1. In `floatterm.lua`, bind `M.config.keymap` (`<leader>te`) in normal mode (`"n"`) only.
2. Add `term_keymap = "<M-t>"` in `M.defaults` and bind it in `{ "n", "t" }` when set.
3. Add `is_alive_terminal(buf)` checking `buftype == "terminal"` and `vim.fn.jobwait({ chan }, 0)[1] == -1`. Delete dead terminal buffers and create a fresh buffer on reopen.
4. Fix comment typos (`presists`, `staus`, `reopen ir`).
5. In `lua/plugins/floatterm.lua`, replace `lazy = false` with `cmd = "FloatTerm"` and `keys` for `<leader>te` (`"n"`) and `<M-t>` (`{ "n", "t" }`).

**AC**:
- `[auto]` V7 passes on both files.
- `[auto]` `nvim --headless "+lua vim.cmd('terminal'); for _,m in ipairs(vim.api.nvim_get_keymap('t')) do assert(not m.lhs:match('^ '), 'space prefix in t-mode: '..m.lhs) end; print('OK')" +qa` prints `OK`.
- `[auto]` V2 shows startup loaded plugin count drops by 1.
- `[manual]` Open terminal with `<leader>te`, type spaces rapidly (zero lag), type `exit`, close float, press `<leader>te` again: a new live shell starts.

**Suggested commit**: `fix(P1-03): remove space prefix from terminal mode and recover dead floatterm shells`

---

### P1-04 · Fix invalid `ltex_plus` settings table — `REQ-04`

**Files**: `lua/plugins/nvim-lspconfig.lua`
**Spec**:
Replace the mixed key/array table under `ltex_plus` (`language = "en-US", "es"`) with `language = "auto"` (or `"en-US"` if English-only is preferred) and add a short comment explaining how to pin one language.

**AC**:
- `[auto]` V7 on `lua/plugins/nvim-lspconfig.lua` passes.
- `[auto]` `nvim --headless "+lua local cfg=vim.lsp.config.ltex_plus; assert(cfg.settings.ltex[1] == nil and type(cfg.settings.ltex.language) == 'string'); print('OK')" +qa` prints `OK`.
- `[manual]` Open a `.tex` file and run `:LspInfo`: `ltex_plus` attaches with no JSON schema warning.

**Suggested commit**: `fix(P1-04): fix invalid ltex_plus language settings table`

---

### P1-05 · Load `telescope-fzf-native` and `telescope-dap` extensions — `REQ-05`

**Files**: `lua/plugins/telescope-nvim.lua`, `lua/config/dap/init.lua`
**Spec**:
1. In `lua/plugins/telescope-nvim.lua`, add a `config = function(_, opts)` block that calls `telescope.setup(opts)`, `pcall(telescope.load_extension, "fzf")`, and `pcall(telescope.load_extension, "dap")`.
2. In `lua/config/dap/init.lua`, if `package.loaded["telescope"]` is already loaded, call `pcall(require("telescope").load_extension, "dap")`.

**AC**:
- `[auto]` V7 passes on both files.
- `[auto]` `nvim --headless "+lua local t=require('telescope'); assert(t.extensions.fzf ~= nil); print('FZF OK')" +qa` prints `FZF OK`.
- `[manual]` Run `:Telescope dap commands` after loading DAP: picker opens with no error.

**Suggested commit**: `fix(P1-05): activate telescope-fzf-native and telescope-dap extensions`

---

### P1-06 · Disable `netrw` at startup and set fixed `nvim-tree` width — `REQ-06`

**Files**: `lua/plugins/nvim-tree.lua`, `lua/core/keymaps.lua`
**Spec**:
1. In `lua/plugins/nvim-tree.lua`, add `init = function()` setting `vim.g.loaded_netrw = 1` and `vim.g.loaded_netrwPlugin = 1`.
2. Add `view = { width = 60 }` to `opts` and delete the custom `config` function (and its commented highlight lines).
3. In `lua/core/keymaps.lua`, remove `:NvimTreeResize 60<CR>` from `<leader>ee`, `<leader>er`, and `<leader>ef`.

**AC**:
- `[auto]` `nvim --headless "+lua assert(vim.g.loaded_netrw == 1 and vim.g.loaded_netrwPlugin == 1); print('OK')" +qa` prints `OK`.
- `[auto]` V6 with pattern `NvimTreeResize 60` returns `exit=1`.
- `[manual]` Press `<leader>ee` twice: tree opens at width 60 and closes cleanly without resizing other splits.

**Suggested commit**: `fix(P1-06): disable netrw in nvim-tree init and set view width in opts`

---

### P1-07 · Make `<leader>bo` safe for modified and unlisted buffers — `REQ-07`

**Files**: `lua/core/keymaps.lua`
**Spec**:
In `<leader>bo`, check `vim.api.nvim_buf_is_valid(buf)`, `buf ~= current`, `vim.bo[buf].buflisted`, and `not vim.bo[buf].modified`. Call `pcall(vim.api.nvim_buf_delete, buf, {})`. Notify if any modified buffers stay open.

**AC**:
- `[auto]` V7 on `lua/core/keymaps.lua` passes.
- `[manual]` Open 3 files, edit file 2 without saving, switch to file 1, press `<leader>bo`: file 3 closes, file 2 stays open with a notice, and no Lua error occurs.

**Suggested commit**: `fix(P1-07): guard <leader>bo against unlisted and modified buffers`

---

### P1-08 · Fix `utils/tmux/tmux.conf` syntax and keybinding overwrite — `REQ-08`

**Files**: `utils/tmux/tmux.conf`, `utils/tmux/README.md`
**Spec**:
1. Fix line 66: `bind h command-prompt -F -p "Link window (session:window):" "link-window -s '%%' -t '#S:'"`.
2. Change line 65 `bind H` (`join-pane`) to `bind b` so line 54 (`bind -r H resize-pane -L 5`) works again.
3. Remove unused `@plugin` lines at lines 3–4 (keep TPM instructions in `utils/tmux/README.md`).
4. Update `utils/tmux/README.md` to match `C-b H`, `C-b b`, and the fixed `C-b h`.

**AC**:
- `[auto]` `tmux -f utils/tmux/tmux.conf -L test-parse start-server \; kill-server` exits with code `0` and zero syntax errors.
- `[auto]` `grep -n "bind -r H" utils/tmux/tmux.conf` and `grep -n "bind b " utils/tmux/tmux.conf` each return 1 match; `grep -n "bind H " utils/tmux/tmux.conf` returns 0 matches.
- `[manual]` Copy to `~/.config/tmux/tmux.conf`, reload (`C-b r`), test `C-b H` left resize and `C-b h` window link.

**Suggested commit**: `fix(P1-08): fix tmux link-window quote and restore C-b H left resize`

---

### P1-09 · Fix async guards in `notebook` and `nvim-diagram` — `REQ-09`

**Files**: `lua/myPlugins/notebook/lua/notebook/kernel.lua`, `lua/plugins/nvim-diagram.lua`
**Spec**:
1. In `kernel.lua`, update `M.initialized(buf)` to accept an optional `buf` and run `status.initialized()` via `vim.api.nvim_buf_call(buf, ...)` when `buf` is valid. Pass `buf` inside `auto_init(buf)` and its timer.
2. In `nvim-diagram.lua` (`<leader>KO`), cap the timer at `300` ticks (30 seconds); stop, close, and notify on timeout.

**AC**:
- `[auto]` V7 passes on both files.
- `[auto]` `grep -n "M.initialized(buf)" lua/myPlugins/notebook/lua/notebook/kernel.lua` finds the buffer-scoped calls.
- `[manual]` Open an `.ipynb` file and immediately switch to another buffer during kernel init: no errors appear and outputs import on the notebook buffer.

**Suggested commit**: `fix(P1-09): scope notebook initialized check to buffer and cap diagram render timer`

---

## 3. Phase 2 — Plugin Integration, DAP & Keymap Architecture

Goal: Zero keymap prefix collisions, single-pass formatting, reliable DAP/Neotest/Java tooling, and clean autocommand hygiene.

### P2-01 · Move DAP breakpoints from `<leader>b*` to `<leader>d*` — `REQ-10`

**Files**: `lua/plugins/nvim-dap.lua`, `lua/config/dap/init.lua`
**Spec**:
Move DAP breakpoint keymaps in both files:
- `<leader>b` -> `<leader>db` (`DAP: Toggle Breakpoint`)
- `<leader>B` -> `<leader>dB` (`DAP: Conditional Breakpoint`)
- `<leader>bl` -> `<leader>dL` (`DAP: Log Point`)
- `<leader>br` -> `<leader>dC` (`DAP: Clear all Breakpoints`)

**AC**:
- `[auto]` V7 passes on both files.
- `[auto]` `nvim --headless "+lua for _,m in ipairs(vim.api.nvim_get_keymap('n')) do assert(m.lhs ~= ' b', 'prefix collision on <leader>b') end; print('OK')" +qa` prints `OK`.
- `[manual]` Press `<Space>b` and pause: `which-key` opens Buffer commands immediately with zero DAP items. Press `<Space>d` and pause: all DAP actions appear together.

**Suggested commit**: `refactor(P2-01): move DAP breakpoint keymaps under <leader>d to remove <leader>b collision`

---

### P2-02 · Stop Rust double formatting and fix `rustaceanvim` init timing — `REQ-11`

**Files**: `lua/plugins/nvim-rustaceanvim.lua`
**Spec**:
1. Move `vim.g.rustaceanvim = { ... }` from `config = function()` to `init = function()`.
2. Remove the `RustFormatting` `BufWritePre` autocmd and `format_sync_grp` so `conform.nvim` (`lsp_format = "fallback"`) formats Rust files once on save.

**AC**:
- `[auto]` V7 passes on `lua/plugins/nvim-rustaceanvim.lua`.
- `[auto]` V6 with pattern `RustFormatting` returns `exit=1`.
- `[manual]` Open a `.rs` file directly (`nvim src/main.rs`) and save (`:w`): `rust-analyzer` formats the file once with no error.

**Suggested commit**: `fix(P2-02): move rustaceanvim config to init and remove duplicate BufWritePre formatter`

---

### P2-03 · Fix DAP adapters, `launch.json`, visual `<leader>dE`, and Neotest DAP — `REQ-12`

**Files**: `lua/config/dap/python.lua`, `lua/config/dap/init.lua`, `lua/plugins/nvim-dap.lua`, `lua/plugins/neotest.lua`
**Spec**:
1. In `lua/config/dap/python.lua`, prefer Mason's `debugpy` venv Python (`stdpath("data") .. "/mason/packages/debugpy/venv/bin/python"`) for `dap.adapters.python.command`, falling back to `active_python()`. Remove `"--reload"` from the FastAPI uvicorn launch config.
2. In `lua/config/dap/init.lua`, register adapter aliases (`debugpy`, `lldb`, `node`, `chrome`) and replace deprecated `load_launchjs` + `DirChanged` autocmd with `vscode_ext.type_to_filetypes` setup.
3. In `lua/plugins/nvim-dap.lua`, set `mode = { "n", "v" }` on `<leader>dE`.
4. In `lua/plugins/neotest.lua`, call `require("dap")` inside the `<leader>nd` key function before `require("neotest").run.run({ strategy = "dap" })`.

**AC**:
- `[auto]` V7 passes on all four files.
- `[auto]` V6 with pattern `load_launchjs` returns `exit=1`.
- `[auto]` `nvim --headless "+lua require('dap'); for _,k in ipairs({'python','debugpy','go','codelldb','lldb','pwa-node','node','pwa-chrome','chrome'}) do assert(require('dap').adapters[k], 'missing '..k) end; print('OK')" +qa` prints `OK`.
- `[manual]` Start fresh Neovim on a pytest file and press `<leader>nd` directly: DAP loads and hits a breakpoint. Select an expression in visual mode and press `<leader>dE`: eval popup opens.

**Suggested commit**: `fix(P2-03): fix Python debugpy path, DAP adapter aliases, visual eval, and neotest DAP loading`

---

### P2-04 · Pass `blink.cmp` capabilities and binary guard to `ftplugin/java.lua` — `REQ-13`

**Files**: `ftplugin/java.lua`
**Spec**:
1. Check `vim.fn.executable(jdtls_bin) == 1` before calling `jdtls.start_or_attach`; warn once via `vim.notify` if missing.
2. Pass `capabilities = ok_blink and blink.get_lsp_capabilities() or nil` to `jdtls.start_or_attach`.

**AC**:
- `[auto]` V7 passes on `ftplugin/java.lua`.
- `[auto]` `grep -n "get_lsp_capabilities" ftplugin/java.lua` returns 1 match.
- `[manual]` Open a Java project file: `jdtls` attaches with completion snippets enabled (or warns cleanly if `jdtls` is not installed).

**Suggested commit**: `fix(P2-04): pass blink.cmp capabilities and binary check to jdtls`

---

### P2-05 · Remove redundant `vim-commentary.lua` — `REQ-14`

**Files**: `lua/plugins/vim-commentary.lua` (delete), `lazy-lock.json`
**Spec**:
Delete `lua/plugins/vim-commentary.lua` and run `nvim --headless "+Lazy! clean" +qa`.

**AC**:
- `[auto]` V6 with pattern `vim-commentary` returns `exit=1`.
- `[auto]` V2 shows total plugin count drops by 1.
- `[manual]` In Lua, Python, and JSX buffers, test `gcc` and visual `gc`: native Treesitter-aware commenting works.

**Suggested commit**: `refactor(P2-05): remove redundant vim-commentary in favor of native gc commenting`

---

### P2-06 · Add `augroup` wrappers and `ColorScheme` persistence for `gitgraph` — `REQ-15`

**Files**: `lua/core/autocmds.lua`, `lua/plugins/nvim-lspconfig.lua`, `lua/plugins/nvim-gitgraph.lua`
**Spec**:
1. Add `group = vim.api.nvim_create_augroup("UserTerminalKeymaps", { clear = true })` to `TermOpen` in `lua/core/autocmds.lua`.
2. Add `UserGoFormatOnSave` and `UserEslintFixOnSave` augroups to the two `BufWritePre` autocmds in `lua/plugins/nvim-lspconfig.lua`.
3. In `lua/plugins/nvim-gitgraph.lua`, wrap the `nvim_set_hl` calls in `set_highlights()`, call it once in `config`, and re-call it on `ColorScheme` inside `UserGitGraphHighlights`.

**AC**:
- `[auto]` V7 passes on all three files.
- `[auto]` `grep -rn "nvim_create_autocmd" lua/core/ lua/plugins/nvim-lspconfig.lua lua/plugins/nvim-gitgraph.lua` shows every autocmd paired with a `group =` field.
- `[manual]` Open `<leader>gL`, run `:colorscheme habamax`, then `:colorscheme arctic`: GitGraph highlight links remain intact.

**Suggested commit**: `fix(P2-06): add augroups to bare autocmds and persist gitgraph highlights across colorscheme changes`

---

### P2-07 · Clean up LSP/Mason duplicates and legacy repo URL — `REQ-16`

**Files**: `lua/plugins/nvim-lspconfig.lua`, `lua/core/options.lua`, `lua/plugins/mason-tool-installer.lua`, `lazy-lock.json`
**Spec**:
1. In `lua/plugins/nvim-lspconfig.lua`: update `"williamboman/mason-lspconfig.nvim"` to `"mason-org/mason-lspconfig.nvim"`, add `"mason-org/mason.nvim"` to `dependencies`, and delete the duplicate `require("mason").setup()` call.
2. In `lua/core/options.lua`: delete the duplicate `vim.diagnostic.config({ float = { border = "rounded" } })` block.
3. In `lua/plugins/mason-tool-installer.lua`: delete duplicate `'ruff'` and `'basedpyright'` entries (already ensured by `mason-lspconfig`).

**AC**:
- `[auto]` V6 with pattern `williamboman` returns `exit=1`.
- `[auto]` V6 with pattern `require("mason").setup` returns `exit=1`.
- `[auto]` `grep -rn "vim.diagnostic.config" lua/` returns 1 match (only in `nvim-lspconfig.lua`).
- `[auto]` V3 prints `OK`.

**Suggested commit**: `refactor(P2-07): deduplicate mason/diagnostic setup and update mason-lspconfig repo URL`

---

### P2-08 · Fix Markdown motions, terminal tmux navigation, Treesitter parsers, and Fugitive commands — `REQ-17`

**Files**: `ftplugin/markdown.lua`, `lua/core/autocmds.lua`, `lua/plugins/nvim-treesitter.lua`, `lua/plugins/nvim-fugitive.lua`
**Spec**:
1. In `ftplugin/markdown.lua`, change `j`/`k` to `v:count == 0 ? 'gj' : 'j'` and `v:count == 0 ? 'gk' : 'k'` with `{ buffer = true, expr = true, silent = true }`.
2. In `lua/core/autocmds.lua`, change terminal `<C-h/j/k/l>` to call `TmuxNavigateLeft/Down/Up/Right`.
3. In `lua/plugins/nvim-treesitter.lua`, add `'cpp'` and `'xml'` to `ensure_installed`.
4. In `lua/plugins/nvim-fugitive.lua`, expand `cmd` to `{ "Git", "G", "Gdiffsplit", "Gvdiffsplit", "Gread", "Gwrite", "Gedit", "Gclog" }`.

**AC**:
- `[auto]` V7 passes on all four files.
- `[manual]` In a Markdown file, press `5j` (jumps 5 real lines) and `j` on a wrapped line (moves 1 visual line).
- `[manual]` Inside a Neovim terminal split beside a tmux pane, press `<C-h>` / `<C-l>`: focus crosses into the tmux pane.
- `[manual]` Start fresh Neovim and run `:G`: Fugitive loads.

**Suggested commit**: `fix(P2-08): fix markdown count motions, terminal tmux navigation, TS parsers, and fugitive cmds`

---

### P2-09 · Lazy-load `openexternal`, migrate `nvim-colorizer`, and add `which-key` groups — `REQ-18`

**Files**: `lua/plugins/openexternal.lua`, `lua/myPlugins/openexternal/lua/openexternal.lua`, `lua/plugins/nvchad-nvim-colorizer.lua` (rename to `nvim-colorizer.lua`), `lua/plugins/which-key.lua`, `lazy-lock.json`
**Spec**:
1. In `lua/plugins/openexternal.lua`, change `lazy = false` to `event = "VeryLazy"`.
2. In `lua/myPlugins/openexternal/lua/openexternal.lua`, fix the header comment (`require("openexternal").setup()`) and attach viewer keymaps to any already-loaded matching buffer during `M.setup()`.
3. Replace `"NvChad/nvim-colorizer.lua"` with `"catgoose/nvim-colorizer.lua"`, disable `names` globally, and enable `names = true` only for `css`, `scss`, `sass`, `less`, and `html`.
4. In `lua/plugins/which-key.lua`, add groups `<leader>o`, `<leader>K`, `<leader>r`, and `<leader>w`.
5. Run `nvim --headless "+Lazy! sync" "+Lazy! clean" +qa`.

**AC**:
- `[auto]` V7 passes on all modified files.
- `[auto]` V2 shows startup loaded count drops by 1 (from lazy-loading `openexternal`).
- `[manual]` Open `nvim paper.tex`: `<leader>os` and `<leader>op` exist. Open a Lua file containing the word `red`: it is not color-highlighted; hex `#ff0000` is highlighted.

**Suggested commit**: `refactor(P2-09): lazy-load openexternal, migrate to catgoose colorizer, and complete which-key groups`

---

## 4. Phase 3 — Repository Hygiene & Documentation Sync

Goal: Clean repo state, consistent lockfile tracking, zero dead code, accurate docs, and upstream credit.

### P3-01 · Fix `.gitignore` conflict with `lazy-lock.json` — `REQ-19`

**Files**: `.gitignore`
**Spec**:
Delete the `# lazy-lock file` comment and `lazy-lock.json` line from `.gitignore` so the tracked lockfile is no longer ignored.

**AC**:
- `[auto]` V5 prints `exit=1` (NOT ignored).
- `[auto]` `git ls-files --ignored --exclude-standard -c` produces empty output.

**Suggested commit**: `fix(P3-01): stop ignoring tracked lazy-lock.json in .gitignore`

---

### P3-02 · Rename `nvim-blimk-cmp.lua` and remove dead code / stray files — `REQ-20`

**Files**: `lua/plugins/nvim-blimk-cmp.lua` -> `lua/plugins/nvim-blink-cmp.lua`, `lua/plugins/colorscheme.lua`, `lua/myPlugins/.DS_Store` (delete), `lua/plugins/nvim-sidekick.lua`
**Spec**:
1. Rename `lua/plugins/nvim-blimk-cmp.lua` to `lua/plugins/nvim-blink-cmp.lua` and remove the commented-out `luasnip` block at the bottom.
2. Trim `lua/plugins/colorscheme.lua` to only the active `arctic.nvim` spec with explicit `lazy = false`.
3. Delete `lua/myPlugins/.DS_Store`.
4. In `lua/plugins/nvim-sidekick.lua`, delete the unused `prompts.custom` example and fix `## **¿Qué implementa este PR*??` to `## **¿Qué implementa este PR?**`.

**AC**:
- `[auto]` V7 passes on `nvim-blink-cmp.lua`, `colorscheme.lua`, and `nvim-sidekick.lua`.
- `[auto]` `test ! -e lua/plugins/nvim-blimk-cmp.lua && test ! -e lua/myPlugins/.DS_Store && echo OK` prints `OK`.
- `[auto]` `wc -l lua/plugins/colorscheme.lua` is under 20 lines.
- `[auto]` V3 prints `OK`.

**Suggested commit**: `chore(P3-02): rename blink-cmp spec, remove dead themes, and clean up stray files`

---

### P3-03 · Sync `README.md`, `nvim-snacks.lua` comments, and add upstream Credits — `REQ-21`

**Files**: `README.md`, `lua/plugins/nvim-snacks.lua`
**Spec**:
1. In `lua/plugins/nvim-snacks.lua`, update the comment above `picker = { enabled = true }` so it accurately states that `Snacks.picker` is enabled (powering `vim.ui.select`, GitHub pickers, and `aiswarm`).
2. In `README.md`:
   - Update `aiswarm.nvim` from local `lua/myPlugins/aiswarm.nvim/` to external plugin `bjsaenzc/aiswarm.nvim` and remove broken local links (`docs/aiswarm-decisions/...`, `scripts/test-aiswarm.sh`, `specs/SDD_JUPYTER_NOTEBOOKS.md`).
   - Update active colorscheme (`arctic.nvim`), `ltex_plus` filetypes (`tex`/`plaintex`/`bib`, `language = "auto"`), `snacks.picker` note, DAP breakpoint keys (`<leader>db/dB/dL/dC`), `floatterm` terminal toggle (`<M-t>`), removed `vim-commentary`, and updated startup plugin counts (from final `V1` and `V2`).
   - Add the `## Credits` section crediting `bcampolo/nvim-starter-kit` (`python` branch) and **Nerd Signals** (`@bjcampolo`).

**AC**:
- `[auto]` `grep -nE "lua/myPlugins/aiswarm|docs/aiswarm-decisions|scripts/test-aiswarm|vim-commentary|kulala" README.md; echo "exit=$?"` returns `exit=1`.
- `[auto]` `grep -n "bcampolo/nvim-starter-kit" README.md` returns at least 1 match.
- `[manual]` Read through `README.md` keymap tables and verify DAP, Buffer, Markdown, and Terminal entries match live Neovim (`<Space>` `which-key`).

**Suggested commit**: `docs(P3-03): sync README with current config and credit bcampolo/nvim-starter-kit`

---

### P3-04 · Sync underlying software dependency versions in `README.md` and `utils/ide-stack.md` — `REQ-22`

**Files**: `README.md`, `utils/ide-stack.md`
**Spec**:
1. Run the live shell version check to confirm tools outside the sandbox (`gh`, `claude`, `codex`, `~/.venvs/nvim/bin/python`, `nvm`):
   ```sh
   gh --version | head -n1
   claude --version
   codex --version
   ~/.venvs/nvim/bin/python --version
   ```
2. Update `utils/ide-stack.md`:
   - Change the reference date from `2026-12-08` to `2026-12-20`.
   - Update all changed versions in Section 1: `git 2.56.1`, `lazygit 0.68.0`, `ripgrep 16.0.0`, `fd 10.5.2`, `tmux 3.8a`, `tree-sitter 0.27.3`, `lua 5.5.1` (noting Neovim embeds LuaJIT 2.1), `ImageMagick 7.1.2-38`, `d2 0.12.0`, `uv 0.14.0`, system `Python 3.15.3` (provider venv pinned to 3.12), `latexmk 4.87` (`TeX Live 2026 / Homebrew`), `clang-format 23.1.8`, `GNU coreutils 9.12`.
   - Add a `cmake / make` row (`cmake 4.5.2`, `GNU Make 3.81`).
   - Update `gh`, `claude`, `codex`, and provider venv versions from step 1.
3. Update `README.md` Requirements table:
   - Update current tested versions (`tmux 3.8a`, `lua 5.5.1`, `latexmk 4.87` / TeX Live 2026, `ripgrep 16.0.0`, `lazygit 0.68.0`, `d2 0.12.0`, `tree-sitter 0.27.3`, `mmdc 12.2.0`, `node 26.14.0`).
   - Add a direct link to `utils/ide-stack.md` for the full version matrix and install commands.
   - Add short compatibility notes for system Lua 5.5.1 vs LuaJIT 2.1 and system Python 3.15.3 vs provider venv Python 3.12.

**AC**:
- `[auto]` `grep -nE "2\.56\.1|0\.68\.0|16\.0\.0|3\.8a|0\.27\.3|5\.5\.1|0\.12\.0|4\.87" utils/ide-stack.md` matches all updated versions.
- `[auto]` `grep -n "utils/ide-stack.md" README.md` returns at least 1 match.
- `[auto]` `grep -nE "3\.8a|5\.5\.1|4\.87" README.md` confirms key updated tool versions appear in the Requirements table.
- `[manual]` Run the Section 8 tool check loop from `utils/ide-stack.md` in a live shell: every required binary prints `ok`.

**Suggested commit**: `docs(P3-04): update underlying dependency versions in README and ide-stack`

---

## 5. Execution Order and Dependencies

```text
Baseline (V1, V2)
  │
  ├── Phase 1 (Bugs & Kulala Removal)
  │     P1-01 (Kulala) ─► P1-02..P1-09 (independent; any order)
  │
  ├── Phase 2 (Plugin & Keymap Architecture)
  │     P2-01 (DAP keys) ─► P2-03 (DAP adapters + visual <leader>dE)
  │     P2-02, P2-04, P2-05, P2-06, P2-07, P2-08, P2-09 (independent)
  │
  └── Phase 3 (Hygiene & Docs — run after Phase 1 & 2)
        P3-01 (.gitignore) ─► P3-02 (cleanup) ─► P3-03 (README + credits) ─► P3-04 (stack dependency versions)
```

---

## 6. Progress Log

| Step | Req ID | Status | Startup (V1) | Plugins (V2) | Owner Commit |
| --- | --- | --- | --- | --- | --- |
| Baseline | — | `[x]` | 151.1 ms | 17/70 | — |
| `P1-01` | `REQ-01` | `[x]` | 70.4 ms | 16/69 | _pending owner commit_ |
| `P1-02` | `REQ-02` | `[x]` | 70.4 ms | 16/69 | _pending owner commit_ |
| `P1-03` | `REQ-03` | `[x]` | 70.4 ms | 16/69 | _pending owner commit_ |
| `P1-04` | `REQ-04` | `[x]` | 70.4 ms | 16/69 | _pending owner commit_ |
| `P1-05` | `REQ-05` | `[x]` | 70.4 ms | 16/69 | _pending owner commit_ |
| `P1-06` | `REQ-06` | `[x]` | 70.4 ms | 16/69 | _pending owner commit_ |
| `P1-07` | `REQ-07` | `[x]` | 70.4 ms | 16/69 | _pending owner commit_ |
| `P1-08` | `REQ-08` | `[x]` | 70.4 ms | 16/69 | _pending owner commit_ |
| `P1-09` | `REQ-09` | `[x]` | 70.4 ms | 16/69 | _pending owner commit_ |
| `P2-01` | `REQ-10` | `[x]` | 69.3 ms | 15/68 | _pending owner commit_ |
| `P2-02` | `REQ-11` | `[x]` | 69.3 ms | 15/68 | _pending owner commit_ |
| `P2-03` | `REQ-12` | `[x]` | 69.3 ms | 15/68 | _pending owner commit_ |
| `P2-04` | `REQ-13` | `[x]` | 69.3 ms | 15/68 | _pending owner commit_ |
| `P2-05` | `REQ-14` | `[x]` | 69.3 ms | 15/68 | _pending owner commit_ |
| `P2-06` | `REQ-15` | `[x]` | 69.3 ms | 15/68 | _pending owner commit_ |
| `P2-07` | `REQ-16` | `[x]` | 69.3 ms | 15/68 | _pending owner commit_ |
| `P2-08` | `REQ-17` | `[x]` | 69.3 ms | 15/68 | _pending owner commit_ |
| `P2-09` | `REQ-18` | `[x]` | 69.3 ms | 15/68 | _pending owner commit_ |
| `P3-01` | `REQ-19` | `[ ]` | | | |
| `P3-02` | `REQ-20` | `[ ]` | | | |
| `P3-03` | `REQ-21` | `[ ]` | | | |
| `P3-04` | `REQ-22` | `[ ]` | | | |
