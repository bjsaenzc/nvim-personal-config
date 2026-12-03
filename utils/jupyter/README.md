# Jupyter Notebooks in Neovim

How `.ipynb` files work in this config: setup, everyday use with examples, kernels and virtual environments, and troubleshooting. Design rationale and the task-by-task plan live in [`specs/SDD_JUPYTER_NOTEBOOKS.md`](../../specs/SDD_JUPYTER_NOTEBOOKS.md) and [`specs/SDD_JUPYTER_PLAN.md`](../../specs/SDD_JUPYTER_PLAN.md).

## What you get

- Open `analysis.ipynb` and edit it as **markdown**: markdown cells are rendered, code cells are ```` ```python ```` fences with full Python highlighting.
- **Run cells** on a real Jupyter kernel; text output appears under the cell, images render inline (kitty graphics through tmux and Ghostty, the same path Mermaid diagrams already use).
- **LSP inside cells**: completion, hover, diagnostics, go-to-definition and rename from `basedpyright` and `ruff`, exactly as in a `.py` file.
- **Kernel management**: pick, switch, restart, interrupt; register any project virtual environment as a kernel in one keystroke.
- **Lossless saves**: `:w` writes a valid `.ipynb`; outputs, execution counts and metadata survive, and outputs produced in Neovim are written into the file so JupyterLab, GitHub and nbviewer show them.
- **Cells as text objects**: `]j` / `[j` move between cells, `vij` / `daj` / `yij` operate on them.

The stack: [jupytext.nvim](https://github.com/goerz/jupytext.nvim) (file conversion), [molten-nvim](https://github.com/benlubas/molten-nvim) (kernel execution and outputs), [quarto-nvim](https://github.com/quarto-dev/quarto-nvim) + [otter.nvim](https://github.com/jmbuhr/otter.nvim) (LSP in cells), [image.nvim](https://github.com/3rd/image.nvim) (images), plus the local glue plugin `lua/myPlugins/notebook/`. All their specs live in `lua/plugins/notebook.lua`.

---

## Setup

### Once per machine

```sh
# 1. Python environment for Neovim's python3 provider (molten, jupytext CLI).
#    Isolated from your projects; ~/.venvs/nvim, Python 3.12 by default.
sh utils/jupyter/bootstrap-provider.sh

# 2. Install the plugins and generate molten's remote-plugin manifest.
nvim --headless "+Lazy! sync" +qa

# 3. Check. Everything should be OK except four optional-module warnings
#    (pnglatex, plotly, kaleido, pyperclip).
nvim "+checkhealth molten vim.provider"
```

Re-running the bootstrap script upgrades the packages. `NVIM_PY_VERSION=3.13 sh utils/jupyter/bootstrap-provider.sh` picks another Python. Remove everything with `rm -rf ~/.venvs/nvim`.

### Once per project

Notebooks run on a **kernel**, and a kernel is a Python interpreter with `ipykernel` installed. The provider venv ships a default kernel called `python3`, but it only sees the standard library. To run notebooks against your project's dependencies, register the project's virtual environment as a kernel:

```sh
cd ~/code/myproj
uv add --dev ipykernel          # or: poetry add --group dev ipykernel / pip install ipykernel
source .venv/bin/activate       # anything that sets $VIRTUAL_ENV
nvim analysis.ipynb
```

Inside Neovim press **`<leader>kk`**. You get a notification like `Registered kernel 'myproj' (/Users/you/code/myproj/.venv/bin/python)`. This is `python -m ipykernel install --user` under the hood; the kernelspec lands in `~/Library/Jupyter/kernels/myproj/` and is visible to JupyterLab too.

From now on, any notebook opened with that venv active, or whose metadata names the `myproj` kernel, starts on it automatically.

---

## Everyday use

### Opening and running a notebook

```sh
source .venv/bin/activate
nvim notebooks/eda.ipynb
```

What happens on open:

1. jupytext converts the JSON to markdown; the buffer is still called `eda.ipynb`.
2. The kernel starts by itself: the one named in the notebook's `kernelspec` if it is registered, otherwise the active venv's kernel, otherwise a picker appears.
3. Outputs stored in the file are shown under their cells (marked `[OLD]`) without running anything.

Then:

| Want to…                          | Do                                                                                                |
| --------------------------------- | ------------------------------------------------------------------------------------------------- |
| Run the cell under the cursor     | `<leader>kr`                                                                                      |
| Run it and move to the next cell  | `<leader>kj` (repeat to step through a notebook)                                                  |
| Run only the current line         | `<leader>kl`                                                                                      |
| Run a few lines of a cell         | select them in visual mode, `<leader>kr`                                                          |
| Run everything above the cursor   | `<leader>ka` (typical after reopening: rebuild state up to where you are)                         |
| Run the whole notebook            | `<leader>kA`                                                                                      |
| Read a long output or copy from it| `<leader>ko` enters the output window; `:q` or any window motion (`<C-h/j/k/l>`) leaves it; `<leader>kh` hides it |
| Clear one cell's output           | `<leader>kd`                                                                                      |
| Save                              | `:w` — writes the `.ipynb` with the outputs you produced                                          |

Outputs are virtual text under the closing fence, so they never end up in the buffer or in your yanks.

### Editing cells

````markdown
# Load data                      ← markdown cell (rendered heading)

```python                        ← code cell
import pandas as pd
df = pd.read_parquet("data/sales.parquet")
df.head()
```
````

| Want to…                              | Do                                                    |
| ------------------------------------- | ----------------------------------------------------- |
| New code cell below the current one   | `<leader>kc` (puts you in insert mode inside the fence) |
| New markdown cell below               | `<leader>km`                                          |
| Jump to next / previous cell          | `]j` / `[j`                                           |
| Select a cell's code                  | `vij`                                                 |
| Delete a whole cell (fence included)  | `daj`                                                 |
| Yank a cell's code                    | `yij`                                                 |
| Move a cell down                      | `dajp` (delete, jump, paste) or `daj` `]j` `P`        |
| Re-indent a cell                      | `=ij`                                                 |
| Run a cell after editing it           | `<leader>kr` (molten replaces the old output)         |

Markdown cells are plain markdown paragraphs between fences. A new heading, list or paragraph is a new markdown cell after the round-trip; jupytext decides cell boundaries from blank lines and fences, the same way JupyterLab's markdown export does.

### LSP in cells

Nothing to do: as soon as a notebook opens, otter attaches `basedpyright` and `ruff` to the code cells. Inside a fence you get the normal keys from `lua/core/autocmds.lua`:

- completion pops up as you type (blink.cmp);
- `<leader>gg` or `K` hover, `<leader>gd` go to definition, `<leader>rr` rename;
- diagnostics refresh on save (`:w`);
- `<leader>gf` formats the current cell with ruff.

Names defined in an earlier cell are known to later cells, because otter mirrors all cells of a language into one hidden buffer in order. IPython magics (`%matplotlib inline`, `!pip list`) are ignored by the language servers.

### Kernels

| Want to…                                          | Do                                                                 |
| ------------------------------------------------- | ------------------------------------------------------------------ |
| Start a kernel by hand / see what is registered   | `<leader>ki` (telescope picker: display name, language, id)        |
| Switch this notebook to another kernel            | `<leader>ks` — existing outputs stay on screen                     |
| Register the active `$VIRTUAL_ENV` as a kernel    | `<leader>kk`                                                       |
| Restart (fresh interpreter, keep outputs)         | `<leader>kR`                                                       |
| Restart and clear all outputs                     | `<leader>kX`                                                       |
| Interrupt a running cell                          | `<leader>kx`                                                       |
| Shut the kernel down                              | `<leader>kq`                                                       |
| Which kernel is attached, is it busy              | `<leader>kI`                                                       |

**Example: a notebook shared by a team.** `report.ipynb` was created in JupyterLab with kernel `python3`. Alice opens it with her project venv active (registered as `report-pipeline`): the file's `python3` kernel is registered here too, so it wins and starts. She presses `<leader>ks`, picks `Python (report-pipeline)`, runs the cells, saves. The `.ipynb` now names `report-pipeline` as its kernel and starts on it directly next time. Bob, who never registered that name, gets the picker instead of an error.

**Example: two environments for one notebook.** Compare pandas 1.x and 2.x behaviour: register both venvs (`<leader>kk` in each), then `<leader>ks` between them and re-run the cell; the previous output stays visible until the new one replaces it.

### Creating a notebook

```vim
:NewNotebook notebooks/experiment      " .ipynb is added; refuses to overwrite
```

or `<leader>kn` from anywhere and type the path. The file is an empty nbformat-4 notebook with a `python3` kernelspec. Add the first cell with `<leader>kc`.

### Saving and outputs

- `:w` runs `jupytext --update`, so the `.ipynb` keeps its outputs, execution counts and metadata even when a kernel was never started. Saves are synchronous and take about 0.3 s.
- If a kernel is attached, the outputs produced in this session are then written into the file (`MoltenExportOutput!`). `<leader>ke` does the same on demand; `<leader>kE` re-imports outputs from the file.
- Formatters do **not** run on notebooks (conform's format-on-save is skipped when `vim.b.notebook` is set), so prettier never rewrites your markdown cells.
- Outputs travel as `display_data` with `text/plain` and image data; HTML outputs (e.g. DataFrame `_repr_html_`) fall back to their text representation.

**Git tip.** Outputs in `.ipynb` files create noisy diffs. Two common answers, both outside Neovim: [`nbstripout`](https://github.com/kynan/nbstripout) as a git filter, or `jupytext --set-formats ipynb,md` pairing so the reviewed file is the markdown one.

---

## Virtual environments and other kernels

The rule is one registered kernel per environment, which is how Jupyter itself works. `<leader>kk` works with any tool whose activation sets `$VIRTUAL_ENV`:

| Tool                | Activate with                                    | Kernel name you get                                             |
| ------------------- | ------------------------------------------------ | --------------------------------------------------------------- |
| uv / venv / pipenv  | `source .venv/bin/activate`, `uv run nvim`       | project directory name (`.venv` and `venv` are resolved to it)  |
| Poetry              | `poetry env activate` / `poetry run nvim`        | project name; `myproj-Ab3dEf9-py3.12` if the venv lives in Poetry's cache (`poetry config virtualenvs.in-project true` avoids that) |
| conda               | not detected (`CONDA_PREFIX`, not `VIRTUAL_ENV`) | register manually, see below                                    |

Manual registration works for anything, including conda and remote interpreters:

```sh
conda activate myenv
python -m ipykernel install --user --name myenv --display-name "Python (myenv)"
```

The picker lists every kernelspec the provider's `jupyter kernelspec list` knows about, so R (IRkernel), Julia (IJulia) or Bash kernels appear once installed and registered. LSP in cells is configured for Python only; to extend it, add `"r"` or `"julia"` to `lspFeatures.languages` in the quarto-nvim spec in `lua/plugins/notebook.lua`, and the tree-sitter parser to `nvim-treesitter.lua`.

Remove a kernel with `~/.venvs/nvim/bin/jupyter kernelspec remove <name>`.

---

## Percent scripts (`# %%`) instead of notebooks

molten also loads in plain `.py` buffers. Select a block and run `:MoltenEvaluateVisual`, or `:MoltenEvaluateLine`, after `:MoltenInit`. The `<leader>k` keymaps and `]j` motions are notebook-only; if you work with percent scripts a lot, the cell query in `lua/myPlugins/notebook/after/queries/markdown/textobjects.scm` has a natural Python counterpart.

---

## Configuration switches

| Variable                            | Default | Effect                                                                                  |
| ----------------------------------- | ------- | --------------------------------------------------------------------------------------- |
| `g:notebook_auto_init`              | on      | `let g:notebook_auto_init = 0` — never start a kernel on open; use `<leader>ki`         |
| `g:notebook_export_on_save`         | on      | `let g:notebook_export_on_save = 0` — `:w` only converts; export with `<leader>ke`     |
| `g:molten_image_provider`           | `image.nvim` | set before startup (`--cmd`) to `none` when no terminal can draw images            |
| `g:molten_virt_text_output`         | `true`  | outputs as virtual lines under the cell; `false` shows them only in the float          |
| `g:molten_output_win_max_height`    | `20`    | height of the output window                                                             |

Molten's full option list is in `:h molten` (or the README linked above); set them in `init` of the molten-nvim spec in `lua/plugins/notebook.lua`.

---

## How it fits together

```text
foo.ipynb ──jupytext --to md──▶ markdown buffer (name foo.ipynb, vim.b.notebook = true)
   ▲                                │ tree-sitter markdown + python injection → highlighting, render-markdown
   │                                │ otter.nvim → hidden .py buffer → basedpyright + ruff → LSP in cells
   └──jupytext --update──:w─────────┤ MoltenExportOutput! (when a kernel is attached)
                                    ▼
                          molten-nvim ◀─ZMQ─▶ ipykernel (provider `python3` or a registered project venv)
                                    │ text → virtual lines under the fence · images → image.nvim → tmux → Ghostty
```

| File                                                            | Role                                                                                                                                                                                      |
| --------------------------------------------------------------- | ----------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `utils/jupyter/bootstrap-provider.sh`                           | creates/upgrades `~/.venvs/nvim` (pynvim, jupyter_client, ipykernel, nbformat, pillow, cairosvg, jupytext)                                                                                |
| `lua/plugins/notebook.lua`                                      | every spec: the local plugin, jupytext.nvim (`--update`, synchronous), molten-nvim (loads on `User NotebookOpen` or python buffers), quarto-nvim + otter.nvim (LSP in cells, cell runner) |
| `lua/myPlugins/notebook/lua/notebook/init.lua`                  | `python3_host_prog` → that venv; detection (`vim.b.notebook`, `User NotebookOpen`), `:NewNotebook`, export-on-save                                                                        |
| `lua/myPlugins/notebook/lua/notebook/kernel.lua`                | kernel picker/switch/register/auto-init                                                                                                                                                   |
| `lua/myPlugins/notebook/lua/notebook/cells.lua`                 | new cells, new notebooks                                                                                                                                                                  |
| `lua/myPlugins/notebook/lua/notebook/keymaps.lua`               | all buffer-local keymaps                                                                                                                                                                  |
| `lua/myPlugins/notebook/after/queries/markdown/textobjects.scm` | defines a cell (`fenced_code_block`) for `]j [j ij aj`                                                                                                                                    |
| `lua/plugins/conform-nvim.lua`                                  | skips format-on-save in notebook buffers                                                                                                                                                  |

---

## Troubleshooting

| Symptom                                                         | Cause / fix                                                                                                                                |
| --------------------------------------------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------ |
| `E492: Not an editor command: MoltenInit`                       | Stale remote-plugin manifest. `:UpdateRemotePlugins`, restart. Do not add a `cmd =` trigger to the molten spec: lazy's stub deletes the real command. |
| `:checkhealth molten` says no healthcheck found                 | molten is lazy-loaded; run `:Lazy load molten-nvim` first (or open a notebook).                                                            |
| Kernel picker is empty                                          | Provider venv missing: `sh utils/jupyter/bootstrap-provider.sh`.                                                                            |
| `<leader>kk` says ipykernel is not installed                    | Add it to the project venv: `uv add --dev ipykernel` / `poetry add --group dev ipykernel` / `pip install ipykernel`.                        |
| `<leader>kk` says no active `$VIRTUAL_ENV`                       | Activate the venv before starting Neovim (`source .venv/bin/activate`, `poetry env activate`). conda: register manually (above).            |
| `ModuleNotFoundError` for a project package                     | The notebook runs on the provider `python3` kernel. `<leader>ks` and pick the project kernel, or register it with `<leader>kk`.             |
| Cell shows `* On Hold` forever                                  | The kernel never became ready: `<leader>kI` for details, `<leader>kR` to restart. Also the normal state in headless Neovim, where molten's tick timer cannot run. |
| Outputs vanish after `:w`                                       | Only outputs produced while a kernel is attached are exported. Start the kernel first, or keep the ones already in the file (they are preserved). |
| `No cell matching cell at line N` on save                       | The cell's text in the buffer differs from the file. Save once more; if it persists, `<leader>kd` the output and re-run the cell.           |
| "file has been changed since reading it" on `:w`                | The `.ipynb` was modified outside Neovim (or by an old export). Answer `y` once; the mtime is refreshed after every export.                 |
| Images do not render                                            | Needs tmux `allow-passthrough on` (in `utils/tmux/tmux.conf`) and Ghostty; open an image in a markdown file to check image.nvim itself.     |
| Prettier reformatted my markdown cells                          | Should not happen (`vim.b.notebook` guard). Check `:lua =vim.b.notebook` is `true` in the buffer; the file must end in `.ipynb`.            |
| Saves feel slow                                                 | Writes are synchronous (~0.3 s, jupytext CLI). Disable export on save if the export is the slow part on large notebooks.                     |
