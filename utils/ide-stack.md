# IDE stack: external tools and versions

Everything this Neovim config needs **outside** of Neovim and its plugins, with
the versions it was developed on, so the same stack can be rebuilt on another
macOS or Linux machine. Plugins, LSP servers, formatters and debuggers are
**not** listed here: lazy.nvim and Mason install them on first launch (see the
[README](../README.md#requirements)).

Shell setup (zsh, Oh My Zsh, Powerlevel10k, fonts) is in [`shell.md`](shell.md).

Versions below were read from the reference machine (macOS, Apple Silicon) on
2026-12-20. "Pinned" means the config depends on that exact behaviour; the rest
only needs a recent release.

> Linux commands target Debian/Ubuntu (`apt`). They were **not** run on a Linux
> machine; package names for Fedora/Arch are usually the same or close.
> Anything marked _macOS only_ has no Linux equivalent in this config.

---

## 1. Version table

| Tool                    | Reference version                  | Needed by                                                          | Pinned?                                   |
| ----------------------- | ---------------------------------- | ------------------------------------------------------------------ | ----------------------------------------- |
| Neovim                  | 0.12.0-dev (`g3afe0c6740`)         | the config itself (`codecompanion.nvim` v20+, `vim.lsp.config()`, treesitter `main`) | ≥ 0.12 required (`codecompanion.nvim` v20+ and molten export fix) |
| git                     | 2.56.1                             | lazy.nvim, fugitive, diffview, gitsigns                            | no                                        |
| git-split-diffs         | 2.3.0                              | `core.pager` for side-by-side terminal diffs                       | no                                        |
| lazygit                 | 0.68.0                             | Snacks lazygit (`<leader>gG`)                                      | no                                        |
| gh                      | 2.108.0                            | Snacks GitHub pickers                                              | no                                        |
| ripgrep                 | 16.0.0                             | Telescope `live_grep`, grug-far                                    | no                                        |
| fd                      | 10.5.2                             | pickers / file search                                              | no                                        |
| jq                      | 1.7.1                              | aiswarm launcher                                                   | no                                        |
| tmux                    | 3.8a                               | pane navigation, image passthrough, aiswarm                        | ≥ 3.3                                     |
| tree-sitter CLI         | 0.27.3                             | nvim-treesitter `main` branch (compiles parsers)                   | ≥ 0.25                                    |
| make / cmake            | GNU Make 3.81 / cmake 4.5.2        | `telescope-fzf-native.nvim`, native builds                         | no                                        |
| Lua                     | 5.5.1 (Neovim embeds LuaJIT 2.1)   | local scripting / luarocks (Neovim plugins run on LuaJIT / Lua 5.1 ABI) | no                                   |
| ImageMagick             | 7.1.2-38                           | image.nvim (`magick`, built under Lua 5.1 via `hererocks`)         | v7 CLI                                    |
| nvm                     | 0.40.3                             | manages node                                                       | no                                        |
| node                    | v26.14.0                           | markdown-preview, package-info, js-debug-adapter, Mason servers, mmdc | no                                     |
| npm                     | 11.21.3                            | npm globals below                                                  | no                                        |
| mermaid-cli (`mmdc`)    | 12.2.0                             | diagram.nvim Mermaid rendering                                     | no (renders at natural vector size via `-c` `useMaxWidth: false` and `-s 2`/`-s 4`) |
| D2 (`d2`)               | 0.12.0                             | diagram.nvim D2 rendering                                          | no                                        |
| uv                      | 0.14.0                             | provider venv (`utils/jupyter/bootstrap-provider.sh`)              | no                                        |
| Python (provider venv)  | 3.12.13 (venv); system is 3.15.3   | molten-nvim, jupytext (isolated venv protects Neovim from system Python upgrades) | venv Python 3.12 via `NVIM_PY_VERSION` |
| rustup / cargo / rustc  | 1.29.0 / 1.94.0 / 1.94.0           | rustaceanvim, rust-analyzer                                        | needs `clippy`, `rustfmt`, `rust-analyzer` |
| Go                      | 1.26.1                             | gopls, delve                                                       | no                                        |
| Java (JDK)              | 17+ (**not installed** on the reference machine) | jdtls                                                 | ≥ 17                                      |
| latexmk                 | 4.87 (`pdfTeX 1.40.29`, TeX Live 2026 / Homebrew) | VimTeX                                              | no                                        |
| clang-format            | 23.1.8 (Homebrew `clang-format`)   | C/C++ formatting (also available via Mason)                        | no                                        |
| GNU coreutils           | 9.12 (Homebrew `coreutils`)        | `gtimeout` / `timeout` for legacy aiswarm v2 boards (macOS only)   | no                                        |
| Claude Code CLI         | 2.1.353                            | sidekick.nvim, aiswarm provider                                    | no                                        |
| Codex CLI               | 0.172.0                            | aiswarm provider                                                   | no                                        |
| Ollama (optional)       | any recent                         | `codecompanion.nvim` local HTTP models (`127.0.0.1:11434`)         | no (use tool-calling models for `<leader>Ci`) |
| ACP CLI bridges (opt.)  | any recent                         | `codecompanion.nvim` ACP agents (`claude-agent-acp`, `codex-acp`, `gemini --experimental-acp`) | no                     |
| Ghostty                 | any recent                         | terminal (kitty graphics for image.nvim)                           | no                                        |
| Skim                    | any recent (_macOS only_)          | VimTeX forward search, `openexternal`                              | no                                        |
| Nerd Font               | JetBrainsMono Nerd Font Mono       | icons and diagnostic signs                                         | no                                        |

---

## 2. macOS (Homebrew)

```sh
# --- Core CLI --------------------------------------------------------------
brew install git ripgrep fd jq tmux lazygit gh wget make cmake coreutils \
  tree-sitter tree-sitter-cli imagemagick lua clang-format d2 uv

# --- Terminal, fonts, PDF viewer --------------------------------------------
brew install --cask ghostty skim font-jetbrains-mono-nerd-font
brew install --cask font-fira-code-nerd-font   # optional fallback

# --- LaTeX (VimTeX); the full MacTeX cask is ~5 GB, texlive formula is lighter
brew install --cask mactex        # or: brew install texlive

# --- Neovim (nightly; Homebrew's `neovim` is the stable release) ------------
brew install --HEAD neovim        # builds nightly, or install the release
                                  # tarball: https://github.com/neovim/neovim/releases/tag/nightly
nvim --version | head -1          # expect 0.12.0-dev or newer

# --- Node via nvm ------------------------------------------------------------
curl -o- https://raw.githubusercontent.com/nvm-sh/nvm/v0.40.3/install.sh | bash
# open a new shell, then:
nvm install 26.14.0 && nvm alias default 26.14.0

# --- Rust (rustup, not brew: rust-analyzer is not Mason-managed here) --------
curl --proto '=https' --tlsv1.2 -sSf https://sh.rustup.rs | sh
rustup component add clippy rustfmt rust-analyzer

# --- Go ----------------------------------------------------------------------
# Download the macOS .pkg from https://go.dev/dl/ (reference: 1.26.1),
# or: brew install go

# --- Java (only needed for jdtls) --------------------------------------------
brew install --cask temurin@21    # any JDK >= 17

# --- Claude Code / Codex CLIs & optional CodeCompanion local/ACP backends -----
# claude  -> ~/.local/bin/claude
# codex   -> ~/.local/bin/codex
# brew install ollama   # optional local LLM daemon for CodeCompanion `ollama` adapter
```

---

## 3. Linux (Debian/Ubuntu)

```sh
# --- Core CLI ----------------------------------------------------------------
sudo apt update
sudo apt install -y git curl wget unzip tar gzip build-essential make cmake \
  ripgrep fd-find jq tmux imagemagick lua5.4 clang-format xclip \
  latexmk texlive-latex-extra python3 python3-venv default-jdk
# Debian/Ubuntu install `fd` as `fdfind`; make the expected name available:
mkdir -p ~/.local/bin && ln -sf "$(command -v fdfind)" ~/.local/bin/fd

# --- Not in apt (or too old): fetch from upstream ----------------------------
# lazygit  https://github.com/jesseduffield/lazygit/releases  (or your distro's package)
# gh       https://cli.github.com/                               (official apt repo)
# d2       curl -fsSL https://d2lang.com/install.sh | sh -s --
# uv       curl -LsSf https://astral.sh/uv/install.sh | sh
# tree-sitter CLI  (after node is installed): npm install -g tree-sitter-cli
#                  or: cargo install tree-sitter-cli

# --- Neovim nightly ----------------------------------------------------------
# Download nvim-linux-x86_64.tar.gz (or arm64) from
# https://github.com/neovim/neovim/releases/tag/nightly, extract it, and put
# its bin/ on PATH, e.g. /opt/nvim/bin.
nvim --version | head -1          # expect 0.12.0-dev or newer

# --- Node via nvm (same as macOS) -------------------------------------------
curl -o- https://raw.githubusercontent.com/nvm-sh/nvm/v0.40.3/install.sh | bash
nvm install 26.14.0 && nvm alias default 26.14.0

# --- Rust and Go (same as macOS) --------------------------------------------
curl --proto '=https' --tlsv1.2 -sSf https://sh.rustup.rs | sh
rustup component add clippy rustfmt rust-analyzer
# Go: https://go.dev/dl/  -> extract to /usr/local/go and add /usr/local/go/bin to PATH

# --- Terminal + font ---------------------------------------------------------
# Ghostty: https://ghostty.org/docs/install/binary
# Nerd Font: download JetBrainsMono.zip from
#   https://github.com/ryanoasis/nerd-fonts/releases  into ~/.local/share/fonts, then `fc-cache -fv`
```

Linux limitations in this config:
- `lua/myPlugins/openexternal` (open in Skim / Preview / Finder) is **macOS only**
  and refuses to run elsewhere.
- VimTeX forward search is configured for Skim; use Zathura on Linux if you need it.
- `coreutils`' `timeout` is already present on Linux, so no extra install.

---

## 4. npm globals (both platforms)

These two are installed globally under the nvm node and must be on `PATH` when
Neovim starts (that is how `mmdc` is found).

```sh
npm install -g @mermaid-js/mermaid-cli@12.2.0 git-split-diffs@2.3.0

# Optional: ACP agent bridges for codecompanion.nvim (`claude_code`, `codex`, `gemini_cli`)
npm install -g @zed-industries/claude-agent-acp @zed-industries/codex-acp @google/gemini-cli
```

`mmdc` downloads a headless Chromium through Puppeteer on first install. On
Linux, a missing shared library or sandbox error is common; install the
Chromium dependencies (`sudo apt install -y libnss3 libatk-bridge2.0-0 libgbm1
libasound2`) and, if running as root or in a container, point `mmdc` at a
Puppeteer config with `--no-sandbox` (`-p puppeteer-config.json`).

Check:

```sh
mmdc --version            # 12.2.0
mmdc -i in.mmd -o out.png -s 2   # natural vector size at 2x scale (`--size` is omitted because it overwrites svg.style.maxWidth)
git-split-diffs --help | head -1
```

---

## 5. git: side-by-side diffs with `git-split-diffs`

`git-split-diffs` renders `git diff`, `git show` and `git log -p` as
side-by-side panes in the terminal. Wire it up as the global pager:

```sh
git config --global core.pager "git-split-diffs --color | less -RFX"
```

This is the only git setting the stack relies on; it lives in `~/.gitconfig`,
not in this repo, so it must be repeated on every machine. To bypass it for one
command: `git --no-pager diff`.

---

## 6. Neovim python provider (molten + jupytext)

```sh
sh utils/jupyter/bootstrap-provider.sh          # creates ~/.venvs/nvim (Python 3.12)
```

Details: [`utils/jupyter/README.md`](jupyter/README.md). Project notebooks also
need `ipykernel` inside each project venv (`uv add --dev ipykernel`).

---

## 7. Terminal configs

**tmux:** copy `utils/tmux/tmux.conf` (steps in
[`utils/tmux/README.md`](tmux/README.md)).

**Ghostty:** the only non-default settings on the reference machine are:

```ini
# macOS: ~/Library/Application Support/com.mitchellh.ghostty/config
# Linux: ~/.config/ghostty/config
font-family = "JetBrainsMono Nerd Font Mono"
theme = "3024 Night"
shell-integration = "zsh"
```

---

## 8. First launch and verification

```sh
git clone <this repo> ~/.config/nvim
nvim --headless "+Lazy! sync" +qa            # plugins
nvim --headless "+MasonToolsInstallSync" +qa  # formatters, debuggers, linters
nvim                                         # then :checkhealth
```

Quick check that every external tool is reachable from the shell that launches
Neovim:

```sh
for t in nvim git git-split-diffs lazygit gh rg fd jq tmux tree-sitter magick \
         node npm mmdc d2 uv cargo rustup go latexmk; do
  command -v "$t" >/dev/null && echo "ok   $t" || echo "MISS $t"
done
```

`java` is only required if you open Java projects.

---

## Keeping this file honest

When a tool or version in the config changes (a new external binary, a new
`mmdc` flag, a Neovim bump), update the table in section 1 and the matching
install block. The README requirements table lists _why_ each tool is needed;
this file lists _how to get the exact one_.
