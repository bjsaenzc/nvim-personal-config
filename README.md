# Neovim IDE Configuration

Personal Neovim configuration used as a full IDE, built incrementally and then consolidated through a spec-driven cleanup (the audit and plan are preserved in git history — PR #30). It runs inside **Ghostty** (terminal) + **tmux** (multiplexer), with **[lazy.nvim](https://github.com/folke/lazy.nvim)** as the plugin manager.

Work covered by this setup:

- **Backend**: Python, C, Java, Go, Rust — each with LSP, formatting, and debugging
- **Frontend**: JavaScript, TypeScript, React (JSX/TSX), HTML/CSS — including Chrome/Node debugging
- **Documentation**: Markdown (rendered in-buffer, browser preview, markdownlint) and LaTeX (VimTeX + Skim, texlab + LTeX+ LSP, latexindent)
- **Jupyter notebooks**: `.ipynb` opened as markdown (jupytext), cells executed on a Jupyter kernel with inline outputs and images (molten-nvim), LSP inside cells (quarto-nvim + otter.nvim), tied together by the local **notebook** plugin — see [Jupyter Notebooks](#jupyter-notebooks)
- **Extras**: test runner (neotest), sessions (persistence), project-wide search & replace (grug-far), Git tooling (gitsigns, fugitive, diffview, gitgraph, snacks gh/lazygit), in-buffer AI chat & inline diff editing (codecompanion.nvim), AI CLI integration (sidekick.nvim), multi-agent task orchestration ([**aiswarm.nvim**](https://github.com/bjsaenzc/aiswarm.nvim): tmux-backed worker agents driven from a persistent Neovim workspace), open-in-external-app (local openexternal plugin)

Leader key: **`<Space>`**. Local leader: **`,`** (used by VimTeX). Press `<Space>` and pause — **which-key** shows every group.

Startup is fully lazy-loaded: ~69 ms with 14 of 68 plugins loaded at startup (measured; the rest load on demand).

---

## Requirements

Full version matrix and macOS/Linux install commands live in **[utils/ide-stack.md](utils/ide-stack.md)** (shell/font setup in [utils/shell.md](utils/shell.md)). Reference versions below were verified on 2026-12-20:

| Tool                                                               | Needed by                                                                                                                                       |
| ------------------------------------------------------------------ | ----------------------------------------------------------------------------------------------------------------------------------------------- |
| **Neovim ≥ 0.12** (currently run on 0.12-dev nightly)              | `codecompanion.nvim` v20+, `vim.lsp.config()` API, `vim.diagnostic.jump`, treesitter `main` branch, `vim.o.winborder`, native `gc`/`gcc` commenting |
| **git** (2.56.1)                                                   | lazy.nvim bootstrap, all git plugins                                                                                                            |
| **A Nerd Font** (Ghostty is set to _JetBrainsMono Nerd Font Mono_) | nvim-web-devicons, diagnostic signs, gitgraph symbols, blink.cmp `nerd_font_variant = 'mono'`                                                   |
| **make + cmake (4.5.2) + a C compiler**                            | `telescope-fzf-native.nvim`, treesitter parser compilation                                                                                      |
| **tree-sitter CLI ≥ 0.25** (0.27.3)                                | `nvim-treesitter` `main` branch parser compilation                                                                                              |
| **Lua** (5.5.1; Neovim embeds LuaJIT 2.1 / Lua 5.1 ABI)            | local scripting; Neovim plugins and `image.nvim` (`hererocks`) run on Lua 5.1 ABI so system Lua 5.5.1 does not conflict                         |
| **node / npm** (node 26.14.0, npm 11.21.3)                         | markdown-preview.nvim (`cd app && npm install`), package-info.nvim, js-debug-adapter, most Mason servers                                        |
| **ripgrep** (16.0.0)                                               | Telescope `live_grep`, grug-far                                                                                                                 |
| **Java 17+ runtime on PATH**                                       | jdtls (Java LSP) — Mason installs jdtls itself, but not the JRE                                                                                 |
| **rust-analyzer + cargo + clippy** (rustc 1.94.0)                  | rustaceanvim (rust-analyzer is _not_ Mason-managed here)                                                                                        |
| **latexmk (4.87) + TeX Live 2026 + Skim.app**                      | VimTeX (compile + forward search on macOS)                                                                                                      |
| **lazygit** (0.68.0)                                               | Snacks lazygit (`<leader>gG`)                                                                                                                   |
| **gh CLI** (2.108.0)                                               | Snacks GitHub pickers                                                                                                                           |
| **ImageMagick (7.1.2-38) / luarocks (magick)**                     | image.nvim (lazy builds this via `hererocks` under Lua 5.1)                                                                                     |
| **mermaid-cli (`mmdc`)** (12.2.0)                                  | diagram.nvim mermaid rendering (natural vector dimensions via `-c` `useMaxWidth: false` and `-s 2` / `-s 4`, avoiding `--size` upscaling)       |
| **D2 (`d2`)** (0.12.0)                                             | diagram.nvim D2 rendering (macOS: `brew install d2`)                                                                                            |
| **tmux ≥ 3.3** (3.8a)                                              | Seamless `<C-h/j/k/l>` pane navigation, image passthrough — see [Terminal Stack](#terminal-stack-ghostty--tmux); aiswarm scheduler + worker sessions |
| **jq (1.7.1)** + **GNU coreutils `timeout` (9.12)**                | aiswarm launcher (`bin/aiswarm`): jq for the launcher and legacy v2 boards; GNU `timeout` only for legacy v2 boards (macOS: `brew install coreutils`) |
| **uv (0.14.0)** + provider venv `~/.venvs/nvim` (Python 3.12.13; system Python is 3.15.3) | Neovim's python3 provider (`sh utils/jupyter/bootstrap-provider.sh`): molten-nvim and `jupytext`. Isolated from system Python 3.15 and project venvs. |
| **ipykernel inside each project venv** (`uv add --dev ipykernel`)  | `<leader>kk` registers the active `$VIRTUAL_ENV` as a Jupyter kernel so notebooks import project dependencies                                  |
| **cursor-agent / claude CLI (2.1.353) / codex (0.172.0)** (optional) | sidekick.nvim AI tools; aiswarm providers (`claude`, `codex`, `gemini`, `aider` — the `mock` provider needs none)                             |
| **ollama / ACP bridges (`claude-agent-acp`, `codex-acp`, `gemini`)** (optional) | codecompanion.nvim local HTTP models (`ollama` on `:11434`) and ACP CLI agents (`claude_code`, `codex`, `gemini_cli`); cloud HTTP adapters need only `curl` |

**Everything else installs itself.** Two Mason mechanisms guarantee binaries on a fresh machine:

- **LSP servers** (mason-lspconfig `ensure_installed`, auto-enabled): `lua_ls`, `basedpyright`, `ruff`, `clangd`, `gopls`, `lemminx`, `marksman`, `vtsls`, `eslint`, `emmet_language_server`, `texlab`, `ltex_plus`
- **Formatters / debuggers / linters** (mason-tool-installer; run `:MasonToolsInstallSync` to force): `stylua`, `prettierd`, `debugpy`, `delve`, `codelldb`, `clang-format`, `jdtls`, `js-debug-adapter`, `markdownlint`, `latexindent`

---

## Installation / Bootstrap

```bash
git clone <this-repo> ~/.config/nvim
nvim
```

`init.lua` bootstraps everything on first launch, in this order:

1. Clones lazy.nvim (stable branch) into `stdpath("data")/lazy/lazy.nvim` if missing.
2. Sets `mapleader = " "` and `maplocalleader = ","` (must happen before lazy loads).
3. Loads `core.options` **before** plugins, so startup-loaded plugins see final option values.
4. `require("lazy").setup("plugins", ...)` — **every file in `lua/plugins/` returning a spec is auto-loaded**. Change detection on, notifications off.
5. Loads `core.keymaps` and `core.autocmds` (not managed by lazy).

To add a plugin: drop a new spec file in `lua/plugins/`. To retire one: delete the file — git history is the archive.

> **`lazy-lock.json` is committed.** Installs are reproducible across machines. Update policy: `:Lazy update` → test → commit the lockfile.

---

## Repository Structure

```
~/.config/nvim
├── init.lua                        # Bootstrap: leaders → options → lazy.nvim → keymaps/autocmds
├── lazy-lock.json                  # Lockfile (tracked — pins every plugin commit)
├── ftplugin/
│   ├── markdown.lua                # Buffer-local: wrap, spelllang (en_us + es; toggle <leader>ms), j/k on wrapped lines
│   ├── java.lua                    # Starts/attaches jdtls with a per-project workspace
│   └── tex.lua                     # Buffer-local <leader>l* VimTeX mirrors + which-key groups
├── spell/
│   ├── es.utf-8.spl                # Spanish spell dictionary
│   └── es.utf-8.sug
├── utils/
│   ├── ide-stack.md                # External tool versions and macOS/Linux install steps
│   ├── shell.md                    # zsh, Oh My Zsh, Powerlevel10k, and font setup
│   ├── jupyter/
│   │   ├── bootstrap-provider.sh   # Creates ~/.venvs/nvim (python3 provider for molten + jupytext)
│   │   └── README.md               # Jupyter notebooks: setup, workflow examples, kernels, troubleshooting
│   └── tmux/
│       ├── tmux.conf               # Ghostty + tmux + Neovim settings and keybindings
│       └── README.md               # tmux installation, shortcuts, and customization
└── lua/
    ├── core/
    │   ├── options.lua             # Editor options (numbers, tabs, undo, folds…)
    │   ├── keymaps.lua             # Global keymaps (buffers, splits, tabs, quickfix…)
    │   └── autocmds.lua            # TermOpen keymaps + buffer-local LSP keymaps (LspAttach)
    ├── config/
    │   ├── snacks-dashboard.lua    # Snacks start screen layout and reopen helper
    │   └── dap/
    │       ├── init.lua            # DAP UI, virtual text, signs, keymaps, launch.json mapping
    │       ├── python.lua          # debugpy: Flask / FastAPI / generic-file configs
    │       ├── go.lua              # Delve: package/file/test/attach configs
    │       ├── c.lua               # codelldb: launch executable / attach (C and C++)
    │       └── js.lua              # vscode-js-debug: pwa-node + pwa-chrome configs
    ├── myPlugins/
    │   ├── floatterm/lua/floatterm.lua       # Hand-written local plugin: floating terminal
    │   ├── openexternal/lua/openexternal.lua # Hand-written local plugin: open in external macOS apps
    │   └── notebook/                         # Hand-written local plugin: Jupyter glue (specs in lua/plugins/notebook.lua)
    │       ├── lua/notebook/init.lua         # setup(): python provider, .ipynb detection → User NotebookOpen, :NewNotebook; setup_molten()
    │       ├── lua/notebook/kernel.lua       # Kernel picker / switch / register $VIRTUAL_ENV / auto-init
    │       ├── lua/notebook/cells.lua        # New code/markdown cells, new .ipynb files
    │       ├── lua/notebook/keymaps.lua      # Buffer-local <leader>k* maps, ]j [j ij aj
    │       └── after/queries/markdown/textobjects.scm # Notebook cells as treesitter text objects
    └── plugins/                    # One lazy.nvim spec per plugin (auto-loaded)
```

---

## Core Options (`lua/core/options.lua`)

- Relative + absolute line numbers, cursorline, `signcolumn=yes`, `termguicolors`, `showmode` off.
- 2-space indentation (`tabstop`/`shiftwidth`/`softtabstop` = 2, `expandtab`).
- `ignorecase` + `smartcase` search; `inccommand=split` live-previews `:substitute`.
- **Persistent undo** (`undofile`) — undo history survives restarts.
- `scrolloff=8` context lines; `confirm` prompts instead of failing on unsaved `:q`.
- `timeoutlen=300` — short pending-mapping wait, so a single `<Esc>` in terminals reaches the program quickly (`<Esc><Esc>` exits terminal mode).
- System clipboard integration (`clipboard+=unnamedplus`).
- Splits open right/below; mouse enabled (`mouse=a`); `-` counts as part of a word.
- **Folding via Treesitter**: `foldmethod=expr` with `v:lua.vim.treesitter.foldexpr()`, `foldlevel=20` (open by default).
- Rich `sessionoptions` — consumed by persistence.nvim.

---

## Plugin Catalog

Names as they appear in `lazy-lock.json`. Support libraries (`plenary.nvim`, `nui.nvim`, `nvim-nio`, `nvim-web-devicons`) are listed with their consumer.

### UI / Appearance

| Plugin                             | Purpose / configuration here                                                                                                                                                                                                                                                                                                                                                                                                                             |
| ---------------------------------- | -------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `sonokai`                          | **Active colorscheme: `sonokai`** (`default` style). Previous colorschemes (`arctic.nvim`, `carbonfox`, …) remain in `colorscheme.lua` / git history.                                                                                                                                                                                                                                                                                                                               |
| `lualine.nvim`                     | Statusline, `theme = "auto"` (follows the colorscheme); filename shown as `parent/filename` (`path = 4`); zero-load `aiswarm` task counts and `codecompanion` active request spinner. `VeryLazy`.                                                                                                                                                                                                                                                                                   |
| `dropbar.nvim`                     | Winbar breadcrumbs (native winbar + LSP/treesitter sources). Replaced the unmaintained barbecue.                                                                                                                                                                                                                                                                                                                                                         |
| `nvim-colorizer.lua` (`catgoose` fork) | Inline color highlighting for hex/rgb()/hsl()/Tailwind/Sass; named color words (`red`, `blue`, …) enabled only in CSS/SCSS/Sass/Less/HTML files.                                                                                                                                                                                                                                                                                                     |
| `snacks.nvim`                      | Multi-tool: dashboard, **indent guides** (sole provider), input, notifier, quickfile, scroll, statuscolumn, word highlights, **gh** and **lazygit**. `picker` module is **enabled** (powers `vim.ui.select`, the gh keys, and aiswarm's pickers), while telescope stays the day-to-day finder (`<leader>f*`). Keys: `<leader>ghi/ghI` issues (open/all), `<leader>ghp/ghP` PRs (open/all), `<leader>Gf` git files, `<leader>gG` lazygit, `<leader>Gs` git status. |
| `which-key.nvim`                   | Keymap discoverability: press `<leader>` and pause for named groups; `<leader>?` shows buffer-local maps. Every mapping carries a `desc`.                                                                                                                                                                                                                                                                                                                |
| `fidget.nvim`                      | LSP progress spinner (dependency of lspconfig).                                                                                                                                                                                                                                                                                                                                                                                                          |

### Navigation / Editing

| Plugin                                                           | Purpose / configuration here                                                                                                                                                                                                                                                                                                                                                                                                                                                                                 |
| ---------------------------------------------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------ |
| `telescope.nvim` (+ `plenary.nvim`, `telescope-fzf-native.nvim`) | Fuzzy finder; fzf native sorter; `filename_first` path display. Lazy-loads via its own `keys` table (`<leader>f…`) and `:Telescope`.                                                                                                                                                                                                                                                                                                                                                                         |
| `harpoon` (**harpoon2** branch, v2 API)                          | Per-project file marks. `<leader>ha` add, `<leader>hh` menu, `<leader>h1`–`h9` jump. Lazy-loads on its keys.                                                                                                                                                                                                                                                                                                                                                                                                 |
| `nvim-tree.lua`                                                  | File explorer (`netrw` disabled in `init`, fixed `view.width = 60`). `<leader>ee` toggle / `<leader>er` focus / `<leader>ef` find file. Lazy on `cmd`.                                                                                                                                                                                                                                                                                                                                                       |
| `nvim-treesitter` (**main branch**)                              | Highlighting + indent, rewritten API: parsers installed via `install()` (25 languages incl. `c`, `cpp`, `java`, `rust`, `xml`, `diff`, `markdown_inline`), enabled per-buffer by a `FileType` autocmd (`vim.treesitter.start()` + treesitter `indentexpr` on normal file buffers). **No `auto_install`** — new languages go in the spec's `ensure_installed` list or `:TSInstall <lang>`. **`tex`/`bib` are deliberately excluded** — VimTeX owns LaTeX highlighting. |
| `nvim-treesitter-textobjects` (**main branch**)                  | Provides `repeatable_move` for demicolon.                                                                                                                                                                                                                                                                                                                                                                                                                                                                    |
| `grug-far.nvim`                                                  | Project-wide search & replace with live ripgrep preview. `<leader>fR` (normal/visual), `:GrugFar`.                                                                                                                                                                                                                                                                                                                                                                                                           |
| `persistence.nvim`                                               | Per-project sessions. `<leader>qs` restore cwd session, `<leader>qS` restore last, `<leader>qd` don't-save-on-exit.                                                                                                                                                                                                                                                                                                                                                                                          |
| `nvim-autopairs`                                                 | Auto-close pairs, treesitter-aware, `<M-e>` fast-wrap. *(Note: `gc`/`gcc` commenting uses Neovim's built-in commenting.)*                                                                                                                                                                                                                                                                                                                                                                                    |
| `nvim-ts-autotag`                                                | Auto close/rename HTML/JSX/XML tags (standalone, works with treesitter main).                                                                                                                                                                                                                                                                                                                                                                                                                                |
| `demicolon.nvim`                                                 | Makes `t/f/]x/[x` motions repeatable with `;`/`,`. `VeryLazy` (a `keys` trigger would break operator-pending `t`/`f`).                                                                                                                                                                                                                                                                                                                                                                                       |
| `refjump.nvim`                                                   | `<leader>}` / `<leader>{` jump between LSP references; `]r`/`[r` repeatable via demicolon. Loads on `LspAttach`.                                                                                                                                                                                                                                                                                                                                                                                             |
| `vim-tmux-navigator`                                             | `<C-h/j/k/l>` and `<C-\>` navigate seamlessly across nvim splits (including terminal buffers) **and** tmux panes.                                                                                                                                                                                                                                                                                                                                                                                            |
| **floatterm** (local, `lua/myPlugins/floatterm/`)                | Hand-written floating terminal: `:FloatTerm` / `<leader>te` (normal mode) and `<M-t>` (normal/terminal mode) toggle a 90%×90% float; shell persists across toggles and restarts cleanly after exit. Lazy on `cmd`/`keys`.                                                                                                                                                                                                                                                                                    |
| **openexternal** (local, `lua/myPlugins/openexternal/`)          | Hand-written, macOS-only (`VeryLazy`): opens the current buffer — or the entry under the cursor in nvim-tree / neo-tree / oil / mini.files / netrw — in an external app. `:OpenIn code\|skim\|preview\|default\|finder` plus `<leader>o*` keymaps (see below). For PDF-producing sources (LaTeX, Markdown, Typst, …) it hands Skim/Preview the **compiled PDF** (vimtex output path when available, else searches `build/`, `out/`, `target/`, …). VS Code opens at the cursor position when the `code` CLI is installed. |
| **notebook** (local, `lua/myPlugins/notebook/`)                  | Hand-written Jupyter glue; its spec and the jupytext/molten/quarto specs all live in `lua/plugins/notebook.lua`. Detects `.ipynb` buffers (`vim.b.notebook`) and fires `User NotebookOpen` to lazy-load molten/quarto; kernel picker/switch/auto-init, `<leader>kk` registers `$VIRTUAL_ENV` as a kernel; new cells/notebooks (`:NewNotebook`); buffer-local `<leader>k*` maps and `]j [j ij aj` cell text objects. Not lazy-loaded (one autocmd). See [Jupyter Notebooks](#jupyter-notebooks). |

### LSP / Completion / Formatting / Diagnostics

| Plugin                                | Purpose / configuration here                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                               |
| ------------------------------------- | ---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `nvim-lspconfig`                      | Native `vim.lsp.config()` API; capabilities from **blink.cmp**; `vim.o.winborder = 'rounded'`. Per-server settings: `lua_ls` (lazydev), `basedpyright` (typeCheckingMode `standard`), `ruff` (lint + code actions), `clangd` (root markers incl. `compile_commands.json`), `gopls` (staticcheck, gofumpt), `vtsls` (inlay hints), `eslint` (fix-all on save autocmd), `emmet_language_server`, `texlab` (LaTeX intelligence, build-on-save off — VimTeX compiles), `ltex_plus` (grammar checker, filetypes trimmed to `tex`/`plaintex`/`bib`, `language = "auto"`). Custom diagnostic signs, severity sort. |
| `mason.nvim` + `mason-lspconfig.nvim` | LSP server installer with `automatic_enable` (list above).                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                 |
| `mason-tool-installer.nvim`           | Guarantees non-LSP binaries exist (formatters, DAP adapters, jdtls — list above). `:MasonToolsInstallSync`.                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                |
| `lazydev.nvim`                        | Lua LSP awareness of the Neovim API while editing this config.                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                             |
| `blink.cmp`                           | **The** completion engine (nvim-cmp was removed). Preset `default`: `<C-y>` accept, `<C-n>/<C-p>` select, `<C-space>` menu/docs, `<C-e>` hide, `<C-k>` signature toggle. Signature help on; **cmdline completion enabled**; sources: lsp, path, snippets (friendly-snippets), buffer, plus per-filetype `codecompanion` (`/`, `#`, `@`, `\`) inside chat buffers.                                                                                 |
| `conform.nvim`                        | Formatting. `<leader>jf` format buffer; format-on-save (1 s, LSP fallback) **except Go**. Formatters: `prettierd`→`prettier` (js/ts/jsx/tsx/json/css/html/yaml), `prettierd`+`markdownlint` (markdown), `stylua` (lua), `ruff_organize_imports`+`ruff_format` (python), `clang_format` (c/cpp), `latexindent` (tex).                                                                                                                                                                                                                                                                                       |
| `trouble.nvim`                        | Pretty diagnostics/lists, lazy on `cmd`/`keys`: `<leader>xx` diagnostics, `<leader>xX` buffer, `<leader>cs` symbols, `<leader>cl` LSP panel, `<leader>xL` loclist, `<leader>xQ` quickfix.                                                                                                                                                                                                                                                                                                                                                                                                                  |
| `nvim-jdtls`                          | Java LSP layer; started per-project by `ftplugin/java.lua` with an isolated workspace per project root (hash-suffixed).                                                                                                                                                                                                                                                                                                                                                                                                                                                                                    |

**LSP keymaps are buffer-local**, defined in an `LspAttach` autocmd (`lua/core/autocmds.lua`) — they only exist where a server is attached. Neovim 0.11 builtins (`grr`, `grn`, `gra`, `gri`, `K`) coexist with the custom `<leader>g*` set.

### Debugging (DAP)

Specs in `lua/plugins/nvim-dap.lua` are declaration-only; all logic lives in `lua/config/dap/`. The whole stack lazy-loads on the first debug keymap.

| Plugin                       | Purpose                                                                                                |
| ---------------------------- | ------------------------------------------------------------------------------------------------------ |
| `nvim-dap`                   | Core debug adapter client.                                                                             |
| `nvim-dap-ui` (+ `nvim-nio`) | Sidebar (scopes/breakpoints/stacks/watches) + tray (repl/console); auto-opens/closes with the session. |
| `nvim-dap-virtual-text`      | Inline variable values while stepping.                                                                 |
| `telescope-dap.nvim`         | Pickers via `:Telescope dap …` (frames, commands, breakpoints — no default maps).                      |

Language configs: **Python** (Mason `debugpy` venv; Flask, FastAPI/uvicorn, current file, venv-aware) · **Go** (Delve; package/file/tests/attach) · **C/C++** (codelldb; launch executable, attach) · **JS/TS/React** (vscode-js-debug; launch node file, attach to `--inspect`, launch Chrome against localhost) · **Rust** (rustaceanvim auto-discovers the same Mason codelldb).

**`.vscode/launch.json` is honored** on demand via `dap.ext.vscode.type_to_filetypes`; recognized types: `python`/`debugpy`, `go`, `lldb`/`codelldb`, `node`/`pwa-node`, `chrome`/`pwa-chrome`.

### Git / GitHub

| Plugin            | Purpose / configuration here                                                                                                                                                                                                  |
| ----------------- | ----------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `gitsigns.nvim`   | Hunk signs in the gutter, staging, preview, blame. `]h`/`[h` hunk motions; `<leader>H*` hunk actions (buffer-local); `<leader>gb` toggles current-line blame.                                                                 |
| `vim-fugitive`    | Classic `:Git` interface.                                                                                                                                                                                                     |
| `diffview.nvim`   | Diff/merge UI; `<leader>dv` smart-toggles.                                                                                                                                                                                    |
| `gitgraph.nvim`   | Commit graph, highlights **linked to standard groups** (follows any colorscheme). `<leader>gL` draws branches+remotes+tags (deliberately not `--all` — keeps stash/worktree refs out). Commit/range selection opens Diffview. |
| snacks gh/lazygit | GitHub issue/PR pickers (`<leader>gh*`) and lazygit (`<leader>gG`) — see UI table.                                                                                                                                            |

### Language-specific

| Plugin                                                           | Purpose / configuration here                                                                                                                                                                                                                                                                                                                                                                      |
| ---------------------------------------------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `vimtex`                                                         | LaTeX: `latexmk` compiler, **Skim** viewer with SyncTeX, noisy warnings filtered. **Sole highlight provider for tex** (treesitter excluded — conceal/math zones need its syntax groups). `vimtex_version_check = 0` because nightly `0.x-dev` builds fail the stable-version gate. Native maps under localleader (`,l…`); `ftplugin/tex.lua` mirrors the main ones to `<leader>l*` (see keymaps). |
| `telescope-bibtex.nvim`                                          | `<leader>sb` — fuzzy-search BibTeX entries, insert citations.                                                                                                                                                                                                                                                                                                                                     |
| `rustaceanvim` (**v6**)                                          | Rust IDE layer (rust-analyzer is _not_ configured via lspconfig; configured in `init`). Buffer-local keys: `<leader>ca` code action, `<leader>dr` debuggables, `<leader>rx` runnables, `K` hover actions. Format-on-save via `conform.nvim` (`lsp_format = "fallback"` → rust-analyzer); clippy on save (modern `check` config shape); DAP via auto-discovered Mason codelldb. |
| `crates.nvim`                                                    | Crate versions inside `Cargo.toml`.                                                                                                                                                                                                                                                                                                                                                               |
| `neotest` (+ `neotest-python`, `neotest-jest`, `neotest-golang`) | Test runner: `<leader>nt` nearest, `<leader>nf` file, `<leader>nd` debug nearest (DAP), `<leader>ns` summary, `<leader>no` output, `<leader>nO` panel, `<leader>nl` re-run last.                                                                                                                                                                                                                  |
| `render-markdown.nvim`                                           | In-buffer Markdown rendering (`ft = { markdown, codecompanion }`): inline heading icons with block backgrounds and bordered sections, thin-bordered code blocks, rounded table corners, quote markers repeated on wrapped lines, blink.cmp checkbox/callout completions. Its own latex module is **disabled** (render-latex.nvim owns that). `<leader>mm` toggles rendering per buffer; `<leader>ms` toggles spell (markdown). |
| `markdown-preview.nvim`                                          | Live browser preview: `:MarkdownPreviewToggle`.                                                                                                                                                                                                                                                                                                                                                   |
| `render-latex.nvim`                                              | Renders LaTeX math inside Markdown buffers.                                                                                                                                                                                                                                                                                                                                                       |
| `image.nvim`                                                     | Inline images, **kitty graphics backend** (Ghostty; needs tmux `allow-passthrough on`). `ft = markdown`. Images scale to the window (`max_width/height_window_percentage = 90`) instead of fixed cell limits.                                                                                                                                                                                     |
| `diagram.nvim`                                                   | Mermaid and D2 diagrams in Markdown/Neorg via image.nvim, **rendered on demand** (`events.render_buffer = {}`): `<leader>KK` opens the diagram under the cursor **in a new tab**, `<leader>KV` opens it **in a right-hand vertical split** (reusing an open diagram split in the current tab), and `<leader>KO` opens a 4× light-themed PNG in the system viewer. Custom interactive viewer opens at smart fit (`min(100%, fit)`) with zoom (`+/=`, `-`, `0`, `1`, `F`) and 2D pan (`hjkl`/`HJKL`, `^`/`$`, `gg`/`G`) via async `magick -crop`. Mermaid: dark theme, transparent background, `-c` (`useMaxWidth: false`), scale 2. D2: Dark Mauve theme (200), scale 1, `--pad 32`. |
| `package-info.nvim` (+ `nui.nvim`)                               | Inline dependency versions in `package.json`. `<leader>Ns` show, `<leader>Nu` update, `<leader>Nd` delete, `<leader>Ni` install, `<leader>Nc` change version.                                                                                                                                                                                                                                     |
| `jupytext.nvim` (goerz)                                          | Opens `.ipynb` as a **markdown** buffer (`jupytext --to md`) and writes it back with `--update`, so outputs, execution counts and metadata in the `.ipynb` survive saves. Not lazy-loaded (owns `BufReadCmd *.ipynb`). Uses the provider venv's `jupytext`.                                                                                                                                       |
| `molten-nvim`                                                    | Runs cells on a Jupyter kernel (pynvim remote plugin; `build = :UpdateRemotePlugins`). Outputs inline as virtual lines under the cell, images via image.nvim, float via `<leader>ko`. Loads on the `User NotebookOpen` event or in python buffers. **No `cmd` trigger on purpose** (it would delete the manifest's `:MoltenInit`).                                                                    |
| `quarto-nvim` + `otter.nvim`                                     | LSP inside code cells: otter mirrors each ```` ```python ```` fence into a hidden buffer, attaches basedpyright + ruff there and proxies completion/hover/diagnostics/goto back. Also the cell runner behind `<leader>kr/ka/kA`. quarto CLI not required.                                                                                                                                             |

### AI

| Plugin                                            | Purpose / configuration here                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                           |
| ------------------------------------------------- | ---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `sidekick.nvim`                                   | Drives AI CLIs (Claude, Antigravity `agy`, cursor-agent, …) in a 45% terminal split. `<C-.>` toggle from any mode, `<leader>aa` toggle, `<leader>ac` open **Claude**, `<leader>ag` open **Antigravity**, `<leader>as` select tool, `<leader>ad` detach, `<leader>at/af/av` send this/file/selection, `<leader>ap` prompt picker. Custom prompts: `python_tests`, `module_docstring`, `update_changelog`, `pr_documentation` (Latin-American Spanish PR docs vs `develop`). |
| [`codecompanion.nvim`](https://github.com/olimorris/codecompanion.nvim) (**v20**) | Buffer-native AI chat (`45%` right vertical split, rendered via `render-markdown.nvim`), inline `edit_file` diff transformations, and Action Palette (`Snacks.picker`) under `<leader>C*`. Configured HTTP adapters: **`anthropic`** (default), **`gemini`**, **`openai`**, and local **`ollama`** (`127.0.0.1:11434`). Configured ACP stdio agents: **`claude_code`** (`claude-agent-acp`), **`gemini_cli`** (`gemini --experimental-acp`), and **`codex`** (`codex-acp`). Auto-loads project rules (`AGENTS.md`, `CLAUDE.md`, `.cursorrules`). Lazy on commands/`<leader>C*` keys. |
| [`aiswarm.nvim`](https://github.com/bjsaenzc/aiswarm.nvim) | Multi-agent orchestrator installed from `bjsaenzc/aiswarm.nvim`. Tasks are queued on a file board (`.aiswarm/`), a scheduler runs each attempt in its own tmux session through a clean headless Neovim worker and a provider CLI (`claude`, `codex`, `gemini`, `aider`, or the token-free `mock`), and a replayable stream feeds the workspace. `<leader>Aa` workspace, `<leader>Ap` picker, `<leader>An` composer (a visual selection becomes prompt context), `<leader>Al` activity, `<leader>Ar` reports. Built on snacks.nvim; lazy on its command/keys. Full write-up: [aiswarm](#aiswarm-multi-agent-orchestrator). |

---

## Keymaps Reference

Leader = `<Space>`. Sources: `lua/core/keymaps.lua`, `lua/core/autocmds.lua` (LSP), `lua/config/dap/init.lua`, and per-plugin `keys` tables. All maps have `desc` — `<leader>` + pause shows them via which-key.

### General / Buffers / Windows / Tabs

| Key                                                                      | Action                                                                                                                                                                           |
| ------------------------------------------------------------------------ | -------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `<leader>ww` / `<leader>wq` / `<leader>qq`                               | Save / save-and-quit / quit without saving                                                                                                                                       |
| `gx`                                                                     | Open URL under cursor (builtin `vim.ui.open`)                                                                                                                                    |
| `<leader>bn` / `<leader>bp`                                              | Next / previous buffer                                                                                                                                                           |
| `<leader>bd` / `<leader>bD`                                              | Close buffer (safe / force)                                                                                                                                                      |
| `<leader>ba` / `<leader>bA`                                              | Close all buffers (safe / force)                                                                                                                                                 |
| `<leader>bo` / `<leader>bx`                                              | Close all but current (without / with keeping splits)                                                                                                                            |
| `<leader>bt`                                                             | Move current buffer to a new tab                                                                                                                                                 |
| `<leader>sv` / `<leader>sh` / `<leader>se` / `<leader>sx`                | Split: vertical / horizontal / equalize / close                                                                                                                                  |
| `<leader>sj` / `<leader>sk` / `<leader>sl` / `<leader>sH`                | Resize split (shorter/taller/wider/narrower)                                                                                                                                     |
| `<leader>to` / `<leader>tx` / `<leader>tn` / `<leader>tp`                | Tab: open / close / next / prev                                                                                                                                                  |
| `<leader>ts`                                                             | Move current tab into another tab as a vsplit (interactive)                                                                                                                      |
| `<C-h/j/k/l>`, `<C-\>`                                                   | Navigate nvim splits ⇄ tmux panes                                                                                                                                                |
| `<Esc><Esc>` (terminal mode)                                             | Back to normal mode; a **single** `<Esc>` is passed through to the program — lazygit cancel, Claude/sidekick interrupt (TermOpen autocmd; `<C-h/j/k/l>` work from terminals too) |
| `<leader>te` / `<M-t>`                                                   | Toggle floating terminal (`<leader>te` normal mode; `<M-t>` normal and terminal mode)                                                                                            |
| `<leader>qo/qf/qn/qp/ql/qc`                                              | Quickfix: open / first / next / prev / last / close                                                                                                                              |
| `<leader>qs` / `<leader>qS` / `<leader>qd`                               | Session: restore cwd / restore last / don't save on exit                                                                                                                         |
| `<leader>cc` / `<leader>cj` / `<leader>ck` / `<leader>cn` / `<leader>cp` | Diff mode: put / get local / get remote / next / prev hunk                                                                                                                       |
| `<leader>?`                                                              | which-key: buffer-local maps                                                                                                                                                     |

### Find / Files

| Key                                                       | Action                                                             |
| --------------------------------------------------------- | ------------------------------------------------------------------ |
| `<leader>ff` / `<leader>fg` / `<leader>fb` / `<leader>fh` | Files / live grep / buffers / help tags                            |
| `<leader>fs` / `<leader>fa`                               | Fuzzy find in buffer / grep in buffer's directory                  |
| `<leader>fr` / `<leader>fo` / `<leader>fi` / `<leader>fm` | Recent files / LSP symbols / incoming calls / treesitter functions |
| `<leader>ft`                                              | Live grep inside the nvim-tree node under cursor                   |
| `<leader>fR` (n, v)                                       | **Find & replace in project** (grug-far)                           |
| `<leader>de`                                              | Telescope error diagnostics                                        |
| `<leader>ee` / `<leader>er` / `<leader>ef`                | nvim-tree: toggle / focus / reveal current file                    |
| `<leader>ha`, `<leader>hh`, `<leader>h1..h9`              | Harpoon: add, menu, jump to mark _n_                               |
| `<leader>sb`                                              | Telescope BibTeX citation search                                   |

### Open in External App (openexternal, macOS)

Acts on the current file buffer, or on the entry under the cursor inside an explorer (nvim-tree, neo-tree, oil, mini.files, netrw). Modified buffers are written first.

| Key                                              | Action                                                                                   |
| ------------------------------------------------ | ---------------------------------------------------------------------------------------- |
| `<leader>oc`                                     | Open in **VS Code** at the cursor position (any buffer; directories open as a workspace) |
| `<leader>oo`                                     | Open in the **macOS default app** (any buffer)                                           |
| `<leader>of`                                     | **Reveal in Finder** (any buffer)                                                        |
| `<leader>os`                                     | Open in **Skim** (buffer-local: PDF/image buffers, PDF-producing filetypes, explorers)   |
| `<leader>op`                                     | Open in **Preview** (same buffers as `<leader>os`)                                       |
| `:OpenIn [code\|skim\|preview\|default\|finder]` | Same actions as a command (tab-completes; no argument = default app)                     |

For LaTeX/Markdown/Typst-style sources, `<leader>os`/`<leader>op` open the **compiled PDF**, not the source — vimtex's known output path first, then `build/`, `out/`, `output/`, `_build/`, `target/`, `.texout/` next to the file.

### LSP / Diagnostics (buffer-local, only where a server is attached)

| Key                                                                                | Action                                                                                                            |
| ---------------------------------------------------------------------------------- | ----------------------------------------------------------------------------------------------------------------- |
| `<leader>gg`                                                                       | Hover                                                                                                             |
| `<leader>gd` / `<leader>Gd` / `<leader>Gh` / `<leader>Tg`                          | Definition (same window / vsplit / hsplit / new tab)                                                              |
| `<leader>gD` / `<leader>gi` / `<leader>gt` / `<leader>gr`                          | Declaration / implementation / type definition / references                                                       |
| `<leader>gs`                                                                       | Signature help                                                                                                    |
| `<leader>rr`                                                                       | Rename (works in Rust buffers too — runnables moved to `<leader>rx`)                                              |
| `<leader>gf` (n, v)                                                                | LSP format (async)                                                                                                |
| `<leader>jf`                                                                       | Format via conform.nvim                                                                                           |
| `<leader>ga`                                                                       | Code action                                                                                                       |
| `<leader>gl` / `<leader>gp` / `<leader>gn`                                         | Diagnostic float / prev / next (`vim.diagnostic.jump`)                                                            |
| `<leader>tr`                                                                       | Document symbols                                                                                                  |
| `<leader>}` / `<leader>{`                                                          | Next / previous LSP reference (refjump; `]r`/`[r` repeatable)                                                     |
| `grr`, `grn`, `gra`, `gri`, `K`                                                    | Neovim 0.11 builtins — also available                                                                             |
| `<leader>xx`, `<leader>xX`, `<leader>cs`, `<leader>cl`, `<leader>xL`, `<leader>xQ` | Trouble panels                                                                                                    |
| Completion (blink.cmp)                                                             | `<C-space>` menu/docs, `<C-n>/<C-p>` select, `<C-y>` accept, `<C-e>` hide, `<C-k>` signature; also on `:` cmdline |

### Debugging (DAP) — defined in `lua/config/dap/init.lua`

| Key                                                       | Action                                                                                 |
| --------------------------------------------------------- | -------------------------------------------------------------------------------------- |
| `<F5>` / `<F10>` / `<F11>` / `<F12>`                      | Continue-start / step over / step into / step out                                      |
| `<leader>db` / `<leader>dB`                               | Toggle breakpoint / conditional breakpoint                                             |
| `<leader>dL` / `<leader>dC`                               | Log point / clear all breakpoints                                                      |
| `<leader>dr` / `<leader>dl` / `<leader>dt` / `<leader>dp` | REPL / re-run last / terminate / pause (in Rust buffers `<leader>dr` = debuggables)    |
| `<leader>du`                                              | Toggle DAP UI panels                                                                   |
| `<leader>dE` (n, v)                                       | Eval under cursor / eval selection (capital E — `<leader>de` is Telescope diagnostics) |
| `:Telescope dap frames/commands/list_breakpoints`         | DAP pickers (no default maps)                                                          |

### Tests (neotest)

| Key                                        | Action                                             |
| ------------------------------------------ | -------------------------------------------------- |
| `<leader>nt` / `<leader>nf` / `<leader>nl` | Run nearest / file / re-run last                   |
| `<leader>nd`                               | Debug nearest test (DAP)                           |
| `<leader>ns` / `<leader>no` / `<leader>nO` | Toggle summary / show output / toggle output panel |

### Git / GitHub

| Key                                                       | Action                                                   |
| --------------------------------------------------------- | -------------------------------------------------------- |
| `]h` / `[h`                                               | Next / previous git hunk (gitsigns, buffer-local)        |
| `<leader>Hs` (n, v) / `<leader>Hr` (n, v)                 | Stage / reset hunk (or selection)                        |
| `<leader>HS` / `<leader>Hp` / `<leader>Hb` / `<leader>Hd` | Stage buffer / preview hunk / blame line / diff vs index |
| `<leader>gb`                                              | Toggle current-line blame (gitsigns)                     |
| `<leader>gG`                                              | Lazygit (snacks)                                         |
| `<leader>dv`                                              | Toggle Diffview                                          |
| `<leader>gL`                                              | Draw git graph                                           |
| `<leader>Gf` / `<leader>Gs`                               | Snacks git files / git status                            |
| `<leader>ghi/ghI/ghp/ghP`                                 | Snacks GitHub issues / PRs (open / all)                  |
| `:Git …`                                                  | Fugitive                                                 |

### Markdown (markdown buffers)

| Key          | Action                                                                                                                      |
| ------------ | --------------------------------------------------------------------------------------------------------------------------- |
| `<leader>mm` | Toggle in-buffer rendering (render-markdown.nvim, current buffer)                                                           |
| `<leader>ms` | Toggle spell check (en_us + es; **off by default** so reading isn't interrupted)                                            |
| `<leader>KK` | Render the diagram under the cursor and open the interactive viewer in a **new tab** (smart initial fit; auto-render in-buffer is disabled) |
| `<leader>KV` | Render the diagram under the cursor and open the interactive viewer in a **right-hand vertical split** (reuses an open diagram split in the current tab) |
| `<leader>KO` | Render the Mermaid/D2 diagram under the cursor as a 4× light-themed PNG (Mermaid: scale 4, `useMaxWidth: false`; D2: scale 2, `--pad 32`) and open it in the system viewer |
| `+/=`, `-`, `0`, `1`, `F`, `hjkl`/`HJKL`, `^`/`$`, `gg`/`G`, `r`, `o`, `q` | Inside diagram viewer (`<leader>KK` / `<leader>KV`): zoom in/out, smart fit (`0`), `100%` native (`1`), expand-to-window (`F`), 20%/50% pan, edge jumps, refresh, open in system viewer, close |

### Jupyter notebooks (buffer-local in `.ipynb` buffers — `lua/myPlugins/notebook/lua/notebook/keymaps.lua`)

| Key                          | Action                                                                                          |
| ---------------------------- | ----------------------------------------------------------------------------------------------- |
| `<leader>ki` / `<leader>ks`  | Init kernel (picker over registered kernelspecs) / switch kernel (outputs kept)                 |
| `<leader>kk`                 | Register the active `$VIRTUAL_ENV` as a kernel (`python -m ipykernel install --user`)            |
| `<leader>kR` / `<leader>kX`  | Restart kernel / restart **and clear outputs**                                                   |
| `<leader>kx` / `<leader>kq`  | Interrupt / shutdown kernel                                                                       |
| `<leader>kI`                 | Kernel info (`:MoltenInfo`)                                                                       |
| `<leader>kr`                 | **Run cell** under the cursor (visual mode: run selection)                                        |
| `<leader>kl`                 | Run current line                                                                                  |
| `<leader>ka` / `<leader>kA`  | Run all cells above / run all cells                                                               |
| `<leader>kj`                 | Run cell and jump to the next one                                                                 |
| `<leader>ko` / `<leader>kh`  | Enter the output window (scroll/copy) / hide it                                                   |
| `<leader>kd`                 | Delete this cell's output                                                                          |
| `<leader>kc` / `<leader>km`  | New code cell / new markdown cell below the current one                                           |
| `<leader>ke` / `<leader>kE`  | Export outputs to the `.ipynb` now / import outputs stored in the `.ipynb`                        |
| `]j` / `[j`                  | Next / previous cell                                                                               |
| `ij` / `aj`                  | Text objects: cell code / whole fence (`vij`, `daj`, `yij`, …)                                    |
| `<leader>kn` (global)        | New notebook: prompts for a path (`:NewNotebook {path}` does the same)                            |

Opening a notebook auto-selects its kernel: the `.ipynb` `kernelspec.name` if registered, else the active `$VIRTUAL_ENV` (if registered with `<leader>kk`), else the picker; stored outputs are then imported so nothing has to re-run. Disable with `let g:notebook_auto_init = 0`.

### LaTeX (buffer-local in `.tex` files — `ftplugin/tex.lua`)

| Key                         | Action                                              |
| --------------------------- | --------------------------------------------------- |
| `<leader>ll`                | Compile (toggle continuous latexmk)                 |
| `<leader>lv`                | View PDF in Skim (forward search)                   |
| `<leader>lc` / `<leader>lC` | Clean aux files / aux + output                      |
| `<leader>le`                | Compile errors (quickfix)                           |
| `<leader>lt`                | Table of contents                                   |
| `<leader>lk` / `<leader>li` | Stop compiler / project info                        |
| `,l…` (localleader)         | VimTeX's full native map set (same commands + more) |
| `,` + pause                 | which-key shows the native VimTeX family            |

VimTeX text objects/motions also apply: `ic`/`ac` commands, `ie`/`ae` environments, `i$`/`a$` math, `]]`/`[[` sections, `cse`/`dse`/`tse` change/delete/toggle environment.

### AI (sidekick.nvim)

| Key                                        | Action                                                           |
| ------------------------------------------ | ---------------------------------------------------------------- |
| `<C-.>` (n,i,t,x) / `<leader>aa`           | Toggle AI CLI                                                    |
| `<leader>ac` / `<leader>ag`                | Toggle Claude / Antigravity (`agy`) directly                     |
| `<leader>as` / `<leader>ad`                | Select installed tool / detach session                           |
| `<leader>at` / `<leader>af` / `<leader>av` | Send this / file / visual selection                              |
| `<leader>ap`                               | Prompt picker (includes the Spanish `pr_documentation` template) |

### AI (codecompanion.nvim — `<leader>C*`)

| Key / command                                  | Action                                                                                                               |
| ---------------------------------------------- | -------------------------------------------------------------------------------------------------------------------- |
| `<leader>Cc` (n, x) / `:CodeCompanionChat Toggle` | Toggle right-hand AI chat buffer (`45%` width)                                                                    |
| `<leader>Cn` / `:CodeCompanionChat`            | Open a new AI chat buffer                                                                                            |
| `<leader>Ca` (x)                               | Add visual selection to the active chat buffer                                                                       |
| `<leader>Ci` (n, x) / `:[range]CodeCompanion`  | Run inline AI prompt on buffer or visual range (`edit_file` diff review)                                             |
| `<leader>CA` (n, x) / `:CodeCompanionActions`  | Open CodeCompanion Action Palette (`Snacks.picker`)                                                                  |
| `<leader>Cp` / `:CodeCompanionCmd `            | Generate an Ex command on the Neovim command line                                                                    |
| `<CR>` (n) / `<C-s>` (n, i) / `<C-c>`          | Inside chat buffer: send message / stop streaming request                                                            |
| `ga` / `gp` / `q`                              | Inside chat buffer: switch HTTP or ACP adapter & model / pin context reference / close chat                          |
| `g1` / `g2` / `g3` / `gda` / `gdr` / `}` / `{` | During diff review: always accept / accept file / reject file / accept hunk / reject hunk / next & prev hunk (`gdr` avoids `gr*` LSP delay) |

### aiswarm (multi-agent orchestrator)

| Key / command                                                   | Action                                                                                                                                 |
| --------------------------------------------------------------- | -------------------------------------------------------------------------------------------------------------------------------------- |
| `<leader>Aa` / `:AISwarm`                                       | Workspace: task list + inspector + activity. `⏎` inspect, `t` output, `R` report, `g` attach, `n` new, `e` edit, `x` cancel, `r` retry, `P` pause, `?` actions, `q` close |
| `<leader>Ap` / `:AISwarm pick`                                  | Live task picker: `⏎` inspect, `<C-t>` output, `<C-r>` report, `<C-x>` cancel, `<C-y>` retry, `<C-g>` attach                             |
| `<leader>An` (n, v) / `:[range]AISwarm new`                     | Composer; a visual selection / range becomes prompt context. `<C-s>` or `:w` queues, `<Esc>` keeps a draft                              |
| `<leader>Al` / `:AISwarm activity`                              | Combined activity feed                                                                                                                 |
| `<leader>Ar` / `:AISwarm results`                               | Reports picker (one entry per task attempt)                                                                                            |
| `:AISwarm inspect\|output\|report\|attach\|cancel\|retry [id]` | Act on the selected task, or open the picker when no id can be resolved                                                                |
| `:AISwarm scheduler start\|stop\|pause\|resume`, `:AISwarm project`, `:AISwarm init`, `:AISwarm migrate --dry-run`, `:AISwarm health` | Scheduler control, board selection, explicit board creation, legacy upgrade, `:checkhealth aiswarm` |

Lowercase `<leader>a` still belongs to Sidekick and `<leader>H` to Git hunks; aiswarm no longer installs any `<leader>H` mapping.

---

## Language Support Summary

| Language            | LSP                                                        | Formatting                                            | Linting                                               | Debugging                                            | Tests                   |
| ------------------- | ---------------------------------------------------------- | ----------------------------------------------------- | ----------------------------------------------------- | ---------------------------------------------------- | ----------------------- |
| **Python**          | `basedpyright` (types) + `ruff` (lint, code actions)       | ruff organize-imports + format on save                | ruff                                                  | debugpy: Flask, FastAPI, current file (venv-aware)   | neotest-python (pytest) |
| **C / C++**         | `clangd`                                                   | `clang-format` on save                                | clangd diagnostics                                    | codelldb: launch / attach                            | —                       |
| **Java**            | `jdtls` (per-project workspaces via `ftplugin/java.lua`)   | jdtls                                                 | jdtls diagnostics                                     | —                                                    | —                       |
| **Go**              | `gopls` (staticcheck, gofumpt)                             | gopls organize-imports + format on save               | staticcheck                                           | Delve: package / file / tests / attach               | neotest-golang          |
| **Rust**            | rust-analyzer via **rustaceanvim v6**                      | rust-analyzer on save                                 | clippy on save                                        | codelldb (auto-discovered): `<leader>dr` debuggables | —                       |
| **JS / TS / React** | `vtsls` (inlay hints) + `eslint` (fix-all on save) + emmet | prettierd/prettier on save                            | eslint                                                | vscode-js-debug: node file / attach / Chrome         | neotest-jest            |
| **Lua**             | `lua_ls` + lazydev                                         | `stylua`                                              | lua_ls                                                | —                                                    | —                       |
| **Jupyter (.ipynb)** | basedpyright + ruff inside cells (otter.nvim)             | ruff via LSP (`<leader>gf`); conform is **off** in notebooks | ruff diagnostics per cell on save                     | —                                                    | molten: run cell/line/selection/all on any registered kernel; images inline |
| **Markdown**        | `marksman`                                                 | prettierd, then markdownlint `--fix` on save          | markdownlint                                          | —                                                    | —                       |
| **LaTeX**           | `texlab` (labels/citations/refs) + `ltex_plus` (grammar)   | `latexindent` via conform; latexmk continuous compile | ltex grammar diagnostics + VimTeX quickfix (filtered) | —                                                    | —                       |
| **XML**             | `lemminx`                                                  | —                                                     | —                                                     | —                                                    | —                       |
| **JSON**            | (via vtsls tooling)                                        | prettierd/prettier                                    | —                                                     | —                                                    | —                       |

All treesitter parsers (25 languages) are declared in `lua/plugins/nvim-treesitter.lua` and installed automatically. LaTeX is deliberately **not** among them — VimTeX's syntax highlighting is richer than the treesitter latex grammar, and the FileType autocmd skips `latex`/`bibtex` explicitly.

---

## Terminal Stack: Ghostty + tmux

Everything runs in **Ghostty → tmux → Neovim**.

The maintained configuration is [utils/tmux/tmux.conf](utils/tmux/tmux.conf). See the [tmux README](utils/tmux/README.md) for installation, the full keybinding reference, and optional TPM setup. From the repository root:

```sh
mkdir -p ~/.config/tmux
cp utils/tmux/tmux.conf ~/.config/tmux/tmux.conf
# Apply to a running tmux server; otherwise start tmux normally.
tmux source-file ~/.config/tmux/tmux.conf
```

The prefix is **`Ctrl-b`**. Press it, release it, then press the binding key:

- `Ctrl-b r` reloads `~/.config/tmux/tmux.conf`.
- `Ctrl-b |` / `Ctrl-b -` split panes; `Ctrl-b c` creates a window, all in the current directory.
- `<C-h/j/k/l>` moves between tmux panes and Neovim splits using the config's built-in tmux bindings and the Neovim `vim-tmux-navigator` plugin.
- `Ctrl-b s` opens the session/window tree; `Ctrl-b S` creates or attaches to a named session; `Ctrl-b g` prompts for an existing session to switch to.
- `Ctrl-b H/J/K/L` resize panes left/down/up/right by 5 (repeatable).
- `Ctrl-b b` prompts for a source pane (for example, `work:1.1`) and moves it into the current window as a side-by-side split.
- `Ctrl-b h` prompts for a window to link into the current session, keeping it shared with the source session.
- The bottom status bar shows the session name and time, with `*` after the active window's name.

Terminal settings are explicit in the file:

- `default-terminal "tmux-256color"`, Ghostty `RGB`/`extkeys` features, and undercurl overrides support true color, extended keys, and diagnostic undercurls.
- `escape-time 0` removes tmux's Escape delay; `focus-events on` forwards focus events to Neovim.
- `allow-passthrough on` lets image.nvim's kitty graphics reach Ghostty for inline images and Mermaid/D2 diagrams; `visual-activity off` disables visual activity messages.
- `set-clipboard on` enables OSC 52 clipboard integration; `mouse on` enables mouse interaction; `history-limit 50000` sets scrollback capacity.

The built-in `<C-h/j/k/l>` tmux bindings work without TPM; follow the [optional TPM setup](utils/tmux/README.md#optional-tpm-setup) if you want plugin management.

**Ghostty** (`~/Library/Application Support/com.mitchellh.ghostty/config`):

```ini
font-family = "JetBrainsMono Nerd Font Mono"
theme = "3024 Night"
shell-integration = "zsh"
```

Ghostty implements the kitty graphics protocol, which is why `image.nvim` uses `backend = "kitty"`. Notebook image outputs (molten-nvim) travel the same path: image.nvim → tmux passthrough → Ghostty.

---

## aiswarm: Multi-Agent Orchestrator

**aiswarm** ([`bjsaenzc/aiswarm.nvim`](https://github.com/bjsaenzc/aiswarm.nvim)) turns tmux into a small local multi-agent control plane and gives it a persistent Neovim workspace. You queue tasks on a file **board**; a scheduler runs each attempt in its **own tmux session** through a clean headless Neovim **worker**; the worker captures output, heartbeats and explicit progress into per-attempt journals; the editor and any external process follow one replayable **stream**.

```text
   Neovim (aiswarm.nvim)                                  external orchestrator process
   workspace · picker · composer · toasts · lualine       aiswarm stream --follow --consumer NAME | aiswarm ack
        ▲ stream frames (control + telemetry)                        ▲
        └────────────── aiswarm stream --follow ─────────────────────┘
                              │ reads
   board (.aiswarm/, or a schema-v2 board upgraded in place)
     board.json                     identity, schema 3, journal generation
     control/journal.jsonl          write-ahead control journal (tasks, attempts, scheduler)
     control/tasks|attempts/*.json  projections (rebuilt from the journal on recovery)
     prompts/<id>/r<rev>.md         immutable prompt revisions
     attempts/<attempt-id>/         stdout/stderr segments, telemetry.jsonl, activity.json, inbox/, report.md
        ▲ lock + validated transactions        ▲ one telemetry writer per attempt
   aiswarm scheduler loop  ──dispatch──▶  tmux aiswarm-<board>-<attempt> ──▶ nvim -l runtime/worker.lua ──▶ provider CLI
```

| Piece | What it is |
| --- | --- |
| `bin/aiswarm` (Bash launcher) | Resolves the board (`$AISWARM_ROOT`, then discovery of the nearest `.aiswarm/`), keeps serving **legacy v2 boards** with the unchanged v2 implementation, and hands **v3 boards** to `runtime/cli.lua`. |
| `runtime/cli.lua`, `runtime/worker.lua` (headless Neovim) | v3 control commands (init, add, set, move, cancel, retry, dispatch, scheduler, snapshot, stream, ack, logs, migrate, doctor) and the supervised worker. They load only the bundled `lua/aiswarm/**` modules, never your config. |
| `lua/aiswarm/` (Neovim client) | `store`, `transport` (stream client), `backend` (async typed CLI client), `project` (explicit board sessions), `ui/*` (workspace, tasks, inspector, activity, composer, picker, actions, layout), `notify`, `health`. |

### Requirements

- **bash 3.2+**, **tmux ≥ 3.2**, **jq** (legacy boards and the launcher), **git** (optional, worktree isolation) and **Neovim 0.10.4+** on the machine that runs the scheduler: v3 workers and streams are headless Neovim processes (`$AISWARM_NVIM` overrides discovery). GNU `timeout` is only needed for legacy v2 boards; v3 workers enforce deadlines themselves.
- Agent CLIs for real work: `claude`, `codex`, `gemini`, `aider` (Cursor is not a target provider). The **`mock`** provider (the default) spends no tokens. Provider-native events (tool calls, usage, input requests) are **not** enabled: every provider gets generic output, heartbeat and explicit-progress telemetry.
- Neovim-side: **snacks.nvim** (pinned in `lazy-lock.json`). `:checkhealth aiswarm` verifies everything.

### Quickstart (mock provider, zero tokens)

```sh
export PATH="$HOME/.local/share/nvim/lazy/aiswarm.nvim/bin:$PATH"
cd ~/some/project
aiswarm init                              # explicit; opening the workspace never creates a board
echo "Say hello and write the report" | aiswarm add --title "hello"
aiswarm scheduler start                   # tmux session aiswarm-<board>-scheduler
aiswarm status                            # or: nvim, then <leader>Aa
aiswarm stream --once --history 50        # what an external orchestrator would read
```

In Neovim: `<leader>Aa` opens the workspace; with no board it offers `c` create, `o` open, `h` health; `n` composes a task (mock is preselected), `S` starts the scheduler when it is stopped.

### Task lifecycle

`queued → running → succeeded | failed | cancelled`. A queued task can be edited (revision-checked), reordered (numeric priorities, rebalanced instead of going negative) and cancelled. Dispatch reserves an immutable **attempt** (own id, ordinal, frozen config, own artifact paths) and spawns the worker; spawn failures release capacity with one recorded outcome. `cancel` stops the attempt's own process tree and never requeues; `retry` creates a fresh attempt while earlier logs and reports stay readable. Dependencies are validated (missing, self, cycles) and a failed upstream shows as an explicit blocker rather than an invented failure. A dead worker is detected by process identity, not by a lingering tmux pane, and becomes `Failed: orphaned`.

### What a worker sees

The rendered prompt carries the mission/interfaces/decisions context, dependency reports, the exact attempt report path, and an absolute progress helper: `aiswarm-progress --phase testing --message "…"` (board/task/attempt come from the environment). Cooperation improves the Activity view; heartbeats and raw output are captured regardless. Report sections are checked for completeness (`complete`, `incomplete`, `missing`); a model's "tests passed" is displayed as *reported*, never as verified.

### Environment variables

`AISWARM_ROOT`, `AISWARM_PROVIDER` (default `mock`), `AISWARM_WIP`, `AISWARM_TICK`, `AISWARM_TIMEOUT`, `AISWARM_MAX_TURNS`, `AISWARM_WORKTREES` (git worktree directory; required for `--isolation worktree`), `AISWARM_NVIM`, `AISWARM_TMUX_SOCKET`, `AISWARM_PROVIDER_EXEC_<id>` (executable override), retention caps `AISWARM_RAW_CAP_BYTES`, `AISWARM_TELEMETRY_CAP_BYTES`, `AISWARM_RETENTION_DAYS`.

### CLI reference (v3 boards)

```text
aiswarm init [--name N] [--wip N] [--worktrees DIR]      aiswarm add [--id ID] [--title T] [--provider P] [--dep ID]... [--priority N] [--timeout S] [--isolation shared|worktree] [--file F]
aiswarm set <id> --expect-revision N [fields]           aiswarm move <id> --first|--last|--before ID|--after ID
aiswarm cancel <id> [--grace S]   aiswarm retry <id>    aiswarm snapshot | status | show <id> | json (v2-shaped)
aiswarm scheduler status|start|stop|pause|resume        aiswarm dispatch | reconcile | attach <id> | peek <id> | wait <id> | gc | down
aiswarm stream [--follow] [--cursor C] [--consumer NAME] [--types lifecycle,progress,...] [--task ID] [--history N]
aiswarm ack --consumer NAME --cursor C                  aiswarm logs <id> [--attempt N] [--stream stdout|stderr] [--offset B] [--limit B] [--follow]
aiswarm progress --task ID --attempt A --phase P --message M   aiswarm report-event --path FILE   aiswarm briefing   aiswarm retention [--dry-run]
aiswarm migrate --dry-run | migrate | migrate --resume | migrate --rollback     aiswarm doctor [--json]
```

Legacy commands (`events`, `tail`, `kill`, `pause`, `resume`, `up`, `loop`, `go`) keep working on both schemas; `kill` prints a warning because it still means cancel **and requeue**.

### Neovim side

`lua/plugins/nvim-aiswarm.lua` registers the plugin (`main = "aiswarm"`), lazy-loads on `:AISwarm` and the `<leader>A` keys, and passes `bin`. Configuration (all validated; invalid values fail before any job or file is created):

```lua
require("aiswarm").setup({
  bin = ".../aiswarm.nvim/bin/aiswarm",
  root = nil,                                   -- explicit board; else $AISWARM_ROOT, nearest .aiswarm/
  ui = { layout = "float", width = 0.92, height = 0.86, icons = "unicode", motion = false, quiet_after_s = 60 },
  telemetry = { enabled = true, heartbeat_ms = 5000, flush_ms = 100, reconcile_ms = 10000 },
  notify = { completed = true, failed = true, input_required = true, started = false, progress = false },
})
```

- **Project sessions**: the board is chosen once per session (`:AISwarm project` shows/switches it; `:cd` only suggests a switch). Only `.aiswarm/` is auto-discovered; any other board path is selected with `:AISwarm project open <root>`.
- **Legacy boards** open read-mostly with a banner; `:AISwarm migrate --dry-run` inventories, `--upgrade` converts in place after a verified backup (`<root>/migration/`), `--resume`/`--rollback` handle interruptions. Migration never starts the scheduler.
- **Workspace** (`:AISwarm`): responsive breakpoints from the interior size (wide ≥110×28: list + inspector + activity tray; medium: list + inspector; narrow: one pane at a time, `Backspace` returns; minimal <40×12: picker only). Sections Running / Attention / Queued / Finished; every state has text, icons are optional (`icons = "ascii"`). The inspector has Overview, Activity, Output (bounded, `f` pauses view following, `G` jumps to the end, `o` opens the full transcript), Report (labelled missing/incomplete/synthesized), Files (with provenance) and Attempts tabs; `p` pins it. Actions capture task/attempt/revision and report "Task changed; review current state" instead of hitting another task.
- **Composer**: prompt-first buffer with Title/Provider/Isolation (advanced fields folded under `<C-a>`), inline diagnostics, autosaved project-scoped drafts (`<Esc>` keeps them, `<C-q>` discards), `<C-e>` exports the old `#:` form, `:AISwarm new --legacy` imports one.
- **Notifications**: actionable failures, completions and input requests only, aggregated in bursts, never replayed on reconnect; the attention badge persists until you view the task. **Statusline**: `require("aiswarm").statusline()` is cached (no I/O) and wired into lualine.
- **Hooks**: `User AISwarmEvent` (normalized control record) is the single event hook.

### Gotchas

- Standalone v3 workers need Neovim on the scheduler machine; `aiswarm doctor` and `:checkhealth aiswarm` say so explicitly.
- `.aiswarm/` is ignored by this repo's `.gitignore`; add it to other projects' ignores.
- Native provider events, an interactive input channel and delivery into a named orchestrator runtime are **not implemented** (plan tasks SDD-101–107); the generic telemetry, the `stream`/`ack` subscription, briefings and copy/export are what ships.
- Real-terminal validation was recorded on macOS only (see the `aiswarm.nvim` repository for evidence and test scripts).

## Jupyter Notebooks

**Full guide with examples: [utils/jupyter/README.md](utils/jupyter/README.md)** (setup, everyday workflow, kernels and virtual environments, troubleshooting).

### Setup (once per machine)

```sh
sh utils/jupyter/bootstrap-provider.sh        # ~/.venvs/nvim: pynvim, jupyter_client, ipykernel, nbformat, pillow, cairosvg, jupytext
nvim --headless "+Lazy! sync" +qa            # installs the plugins and runs :UpdateRemotePlugins
nvim "+checkhealth molten vim.provider"      # everything OK except the optional pnglatex/plotly/kaleido/pyperclip
```

**Per project**: `uv add --dev ipykernel` (or `pip install ipykernel`), activate the venv, open any notebook and press `<leader>kk`. From then on notebooks whose `kernelspec.name` matches — or any notebook opened with that venv active — start on that kernel automatically.

**Workflow**: `nvim analysis.ipynb` → the kernel starts and stored outputs appear → move between cells with `]j`/`[j`, run with `<leader>kr` (or `<leader>kj` to run and advance), add cells with `<leader>kc`/`<leader>km`, `:w` writes the `.ipynb` (outputs included). `:NewNotebook path/name` creates an empty notebook.

### Flow of a notebook buffer

```text
foo.ipynb ──jupytext --to md──▶ markdown buffer (name foo.ipynb, vim.b.notebook = true)
   ▲                                │ treesitter markdown + python injection → highlighting, render-markdown
   │                                │ otter.nvim → hidden .py buffer → basedpyright + ruff → LSP in cells
   └──jupytext --update──:w─────────┤ MoltenExportOutput! (when a kernel is attached)
                                    ▼
                          molten-nvim ◀─ZMQ─▶ ipykernel (provider `python3` or a registered project venv)
                                    │ text → virtual lines under the fence · images → image.nvim → tmux → Ghostty
```

## Markdown Spell-check Languages

Markdown buffers configure Neovim's built-in spell checker with English and Spanish (`en_us,es`), but spell is **off by default** so misspelling underlines don't interrupt reading — toggle it with `<leader>ms` (keymap lives in `lua/plugins/nvim-rendermarkdown.lua`; the `spelllang` dictionaries in `ftplugin/markdown.lua`). Spanish is included in this repository under `spell/`; Neovim supplies the English fallback dictionary (`en`) from its runtime. When enabled, misspellings are underlined and `z=` shows replacement suggestions.

To add another language, first add its code to `ftplugin/markdown.lua`, then open a Markdown buffer and tell Neovim to load it. For example, French:

```lua
vim.opt_local.spelllang = { "en_us", "es", "fr" }
```

```vim
:setlocal spelllang=en_us,es,fr
```

If the dictionary is missing, Neovim prompts to download it; accept the prompt. The files are stored in the writable `spell/` runtime directory. Use the same process for another supported code, such as `pt` for Portuguese. Commit the resulting `.spl` file (and its optional `.sug` suggestions file) under `spell/` so a fresh clone has the dictionary too.

This affects only Neovim's spelling highlights and `z=` suggestions. `ltex_plus` grammar diagnostics have their own language setting in `lua/plugins/nvim-lspconfig.lua`.

---

## Nuances & Gotchas

- **Treesitter `main` branch — no auto-install**: opening a filetype whose parser isn't in the `ensure_installed` list gives plain highlighting. Add it to `lua/plugins/nvim-treesitter.lua` or `:TSInstall <lang>`.
- **Rust buffers rebind two keys**: `<leader>rx` = runnables, `<leader>dr` = debuggables (buffer-local, from rustaceanvim). `<leader>rr` rename works everywhere, Rust included.
- **`<leader>de` vs `<leader>dE`**: lowercase opens Telescope error diagnostics; capital evaluates an expression in a DAP session.
- **Format-on-save**: conform formats everything (including Rust via `lsp_format = "fallback"`) _except_ Go (`gopls` autocmd) and Jupyter notebooks; eslint fix-all additionally runs on JS/TS saves.
- **Python projects**: ruff and basedpyright read `pyproject.toml` / `ruff.toml` / `pyrightconfig.json` from the project root natively. (The old pylsp `.code_quality/` discovery was retired with the pylsp → basedpyright+ruff migration.)
- **`.vscode/launch.json` is honored** on demand via `dap.ext.vscode.type_to_filetypes` — types `python`/`debugpy`, `go`, `lldb`/`codelldb`, `node`/`pwa-node`, `chrome`/`pwa-chrome`.
- **jdtls needs Java 17+ on PATH** and is slow on first open of a project (it indexes into a per-project workspace under `stdpath("data")/jdtls-workspaces/`).
- **Harpoon v2 storage**: marks made with the old v1 (pre-migration) are not carried over — re-add per project.
- **Markdown buffers change navigation**: `ftplugin/markdown.lua` remaps `j`/`k` to `v:count == 0 ? 'gj' : 'j'` (keeping count motions like `5j` intact) and configures **English + Spanish** spell dictionaries (spell itself is off until `<leader>ms`) — strictly buffer-local.
- **LSP keymaps only exist where a server is attached** (LspAttach autocmd) — in a plain scratch buffer, `<leader>gd` does nothing rather than erroring.
- **Two pickers coexist**: telescope owns `<leader>f*` (with `telescope-fzf-native` enabled); `Snacks.picker` (enabled) powers `vim.ui.select`, the `<leader>gh*` GitHub keys, `codecompanion.nvim`'s Action Palette and `/file`/`/buffer`/`/symbols` slash commands, and aiswarm's pickers (`:AISwarm pick`, `:AISwarm results`).
- **gitgraph deliberately avoids `--all`** to keep Claude Code worktree/stash refs out of the graph.
- **openexternal is macOS-only** (`open`/`open -a`) and its Skim/Preview maps (`<leader>os`/`<leader>op`) are **buffer-local** — they only exist in PDF/image buffers, PDF-producing filetypes, and explorer buffers. `<leader>oc`/`<leader>oo`/`<leader>of` are global. Cursor-position opening in VS Code requires the `code` shell command (Cmd+Shift+P → "Install 'code' command in PATH").
- **Prefix conventions**: `<leader>a*` sidekick vs `<leader>A*` aiswarm vs `<leader>C*` CodeCompanion (`<leader>c*` stays diff / Trouble symbols); `<leader>b*` buffers vs `<leader>d*` DAP (incl. `<leader>db/dB/dL/dC` breakpoints); `<leader>h*` harpoon vs `<leader>H*` git hunks; `<leader>n*` tests vs `<leader>N*` package.json — capitals disambiguate deliberately.
- **CodeCompanion API keys & Keychain fallback**: HTTP and ACP adapters check `$ANTHROPIC_API_KEY`, `$GEMINI_API_KEY`, and `$OPENAI_API_KEY` first, and fall back on macOS to `security find-generic-password -w -s <ENV_NAME>` (store once via `security add-generic-password -a "$USER" -s ANTHROPIC_API_KEY -w "sk-ant-..."`) so secrets never touch Lua files.
- **CodeCompanion v20 inline edits + Ollama**: v20's inline interaction (`<leader>Ci`) applies edits via the `edit_file` tool, so local `ollama` models used for inline edits must support function/tool calling (e.g. `qwen2.5-coder:14b`, `qwen3:8b`, `llama3.1:8b`).
- **VimTeX owns tex highlighting**: the treesitter FileType autocmd returns early for `latex`/`bibtex`. If LaTeX highlighting ever looks broken, check that no stray `latex.so` parser is being picked up (`:lua =vim.api.nvim_get_runtime_file('parser/latex*', true)` should be empty) — see the migration section below.
- **VimTeX on nightly builds**: its version gate wants stable ≥ 0.12.4 and rejects `0.x-dev` nightlies (silently disabling _everything_ — no commands, no maps, no syntax). The spec sets `vim.g.vimtex_version_check = 0` to bypass it.
- **Notebooks: run `:UpdateRemotePlugins` after molten updates** (lazy's `build` hook does it on install/update). If `:MoltenInit` says "Not an editor command", the manifest at `~/.local/share/nvim/rplugin.vim` is stale — or someone re-added a `cmd =` trigger to the molten spec.
- **Notebooks: formatters are off** — conform's `format_on_save` returns early when `vim.b.notebook` is set, so prettierd/markdownlint never rewrite cells. Format a cell's Python with `<leader>gf` (ruff through otter).
- **Notebook saves are synchronous** (`async_write = false`, ~0.3 s: the jupytext CLI runs on every `:w`) so that the export-on-save below sees the finished file; outputs export only while a kernel is attached (`MoltenExportOutput!`, ~0.5 s on big notebooks) — `let g:notebook_export_on_save = 0` to skip it and use `<leader>ke` manually.
- **Notebooks are markdown buffers**: `ftplugin/markdown.lua` applies (`j`/`k` on wrapped lines, spell dictionaries), render-markdown renders headings/fences, and the jupytext YAML header at the top is part of the file — leave it alone.
- **Kernels are per venv**: the provider venv's `python3` kernel sees only the standard library; register each project's venv once with `<leader>kk` (needs `ipykernel` in that venv). Kernelspecs live in `~/Library/Jupyter/kernels/`; remove with `~/.venvs/nvim/bin/jupyter kernelspec remove <name>`.
- **Provider venv is pinned to Python 3.12** (`NVIM_PY_VERSION=3.13 sh utils/jupyter/bootstrap-provider.sh` to change); it is never the kernel for real work.
- **ltex_plus is slow to attach** (~10 s, Java) — grammar diagnostics appear a moment after texlab/marksman. Its filetypes are trimmed to `tex`/`plaintex`/`bib`; it no longer grabs markdown/gitcommit/html/text buffers. Language is `auto` (automatic English/Spanish detection; pin `en-US` or `es` in `nvim-lspconfig.lua` if preferred).

---

## Reproducing the LaTeX Setup on Another Machine

Everything config-side ships with this repo — vimtex spec (viewer, compiler, version-check bypass), `ftplugin/tex.lua` keymaps, `texlab`/`ltex_plus` in `ensure_installed`, and the treesitter tex exclusion. On a **fresh machine** the normal bootstrap is enough:

1. Install the external prerequisites: a TeX distribution with `latexmk`, and **Skim.app** (macOS PDF viewer with SyncTeX).
2. Clone + open `nvim` — lazy installs plugins, Mason auto-installs `texlab` and `ltex-ls-plus`; run `:MasonToolsInstallSync` for `latexindent`.
3. Done. Open a `.tex` file and verify (step "Verify" below).

A machine that **ran this config before the treesitter `main`-branch migration** needs one extra cleanup. The old `master` branch compiled parsers _inside the plugin directory_, and that folder survives the branch switch. Those stale binaries stay on the runtimepath, silently treesitter-highlighting filetypes outside the curated list — including LaTeX, where they override VimTeX — and can mispaint buffers when paired with the `main` branch's newer query files.

```bash
# 1. Detect: any .so files here are stale master-era leftovers
ls ~/.local/share/nvim/lazy/nvim-treesitter/parser/*.so

# 2. Clean up: move the folder out of the plugin (reversible; or just delete it)
mv ~/.local/share/nvim/lazy/nvim-treesitter/parser \
   ~/.local/share/nvim/lazy/nvim-treesitter-stale-parsers-backup

# 3. Confirm the real (main-branch) parsers are intact — the curated set lives here
ls ~/.local/share/nvim/site/parser/
```

If step 3 shows parsers missing, open nvim and run `:TSInstall <lang>` (or just wait — the spec's `install()` call fetches missing ones on startup). After a few days without regressions, delete the backup folder.

**Verify** (in a `.tex` buffer):

- `:LspInfo` → `texlab` attached immediately; `ltex_plus` joins ~10 s later.
- `:lua =vim.treesitter.highlighter.active[vim.api.nvim_get_current_buf()]` → `nil` (VimTeX syntax is the provider, not treesitter).
- `<leader>ll` starts continuous compilation; `<leader>lv` forward-searches into Skim.
- Sanity-check the other direction: in a `.lua` or `.py` buffer the same `highlighter.active` probe returns a table (treesitter on).

---

## Credits

This configuration started from [bcampolo/nvim-starter-kit](https://github.com/bcampolo/nvim-starter-kit) (the [`python` branch](https://github.com/bcampolo/nvim-starter-kit/tree/python)) by `bcampolo` ([Nerd Signals on YouTube](https://www.youtube.com/@bjcampolo)).
