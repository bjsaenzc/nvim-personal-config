#!/usr/bin/env sh
# Creates/updates the Python environment used by Neovim's python3 provider
# (molten-nvim remote plugin, jupytext CLI). Isolated from project venvs on
# purpose: a broken project venv must never break the editor.
#
#   sh utils/jupyter/bootstrap-provider.sh          # create or upgrade
#   NVIM_PY_VERSION=3.13 sh utils/jupyter/bootstrap-provider.sh
#   rm -rf ~/.venvs/nvim                            # remove
#
# Idempotent: safe to re-run (re-running upgrades the packages).
set -eu
VENV="${NVIM_PY_VENV:-$HOME/.venvs/nvim}"
PY="${NVIM_PY_VERSION:-3.12}"
command -v uv >/dev/null 2>&1 || { echo "uv is required: https://docs.astral.sh/uv/"; exit 1; }
[ -x "$VENV/bin/python" ] || uv venv "$VENV" --python "$PY"
uv pip install --python "$VENV/bin/python" --upgrade \
  pynvim jupyter_client ipykernel nbformat pillow cairosvg jupytext
"$VENV/bin/python" -c "import pynvim, jupyter_client, nbformat; print('provider venv OK:', '$VENV')"
