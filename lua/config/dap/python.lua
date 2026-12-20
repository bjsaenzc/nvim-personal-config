-- Python DAP adapter (debugpy) + launch configurations for:
--   · Flask
--   · FastAPI / Uvicorn
--   · Generic script (venv-aware)
--
-- Prerequisites:
--   :MasonToolsInstallSync (installs debugpy — see mason-tool-installer.lua)

local dap = require("dap")

-- ─────────────────────────────────────────────────────────────────────────────
-- Helper: resolve the active Python interpreter
-- Checks $VIRTUAL_ENV first, then falls back to whatever `python3` / `python`
-- is on $PATH. Used as pythonPath for target scripts and as adapter fallback.
-- ─────────────────────────────────────────────────────────────────────────────
local function active_python()
  local venv = os.getenv("VIRTUAL_ENV")
  if venv then
    return venv .. "/bin/python"
  end
  return vim.fn.exepath("python3") ~= "" and vim.fn.exepath("python3")
      or vim.fn.exepath("python")  ~= "" and vim.fn.exepath("python")
      or "python3"
end

-- ─────────────────────────────────────────────────────────────────────────────
-- Adapter
-- Prefer Mason's isolated debugpy virtualenv so debugging works even when a
-- project venv does not have debugpy installed.
-- ─────────────────────────────────────────────────────────────────────────────
local mason_debugpy = vim.fn.stdpath("data") .. "/mason/packages/debugpy/venv/bin/python"
local adapter_python = vim.fn.executable(mason_debugpy) == 1 and mason_debugpy or active_python()

dap.adapters.python = {
  type    = "executable",
  command = adapter_python,
  args    = { "-m", "debugpy.adapter" },
}

-- ─────────────────────────────────────────────────────────────────────────────
-- Launch configurations
-- ─────────────────────────────────────────────────────────────────────────────
dap.configurations.python = {

  -- ── Flask ─────────────────────────────────────────────────────────────────
  -- --no-debugger / --no-reload prevent Flask from spawning a child process
  -- that would bypass the DAP session.
  {
    type       = "python",
    request    = "launch",
    name       = "Flask (app.py)",
    module     = "flask",
    pythonPath = active_python,
    env        = {
      FLASK_APP   = "app.py",
      FLASK_DEBUG = "1",
    },
    args       = { "run", "--no-debugger", "--no-reload" },
    jinja      = true, -- enable Jinja2 template debugging
  },

  -- ── FastAPI / Uvicorn ─────────────────────────────────────────────────────
  -- Omit --reload so uvicorn does not spawn a child process that bypasses DAP.
  {
    type       = "python",
    request    = "launch",
    name       = "FastAPI — uvicorn (main:app)",
    module     = "uvicorn",
    pythonPath = active_python,
    args       = { "main:app" },
  },

  -- ── Generic script ────────────────────────────────────────────────────────
  -- Debug any standalone .py file; automatically picks the active venv.
  {
    type       = "python",
    request    = "launch",
    name       = "Run current file",
    program    = "${file}",
    pythonPath = active_python,
  },
}
