-- Jupyter kernels: discovery, picker, init/switch,
-- registering the active venv, and auto-init on notebook open.

local M = {}

local PROVIDER_BIN = vim.fn.expand("~/.venvs/nvim/bin")

local cache = { specs = nil, at = 0 }

--- List registered Jupyter kernelspecs (as seen by the provider venv's jupyter).
--- Async; `cb(specs)` gets `{ name = { display_name=, language=, argv= } }` (may be empty).
function M.kernelspecs(cb, force)
  if not force and cache.specs and (vim.uv.now() - cache.at) < 30000 then
    cb(cache.specs)
    return
  end
  local jupyter = PROVIDER_BIN .. "/jupyter"
  if vim.fn.executable(jupyter) ~= 1 then
    vim.notify("Notebook: " .. jupyter .. " not found — run utils/jupyter/bootstrap-provider.sh", vim.log.levels.ERROR)
    cb({})
    return
  end
  vim.system({ jupyter, "kernelspec", "list", "--json" }, { text = true }, function(proc)
    local specs = {}
    if proc.code == 0 then
      local ok, data = pcall(vim.json.decode, proc.stdout)
      if ok and type(data) == "table" then
        for name, entry in pairs(data.kernelspecs or {}) do
          local spec = entry.spec or {}
          specs[name] = { display_name = spec.display_name or name, language = spec.language or "?", argv = spec.argv }
        end
      end
    else
      vim.schedule(function()
        vim.notify("Notebook: jupyter kernelspec list failed:\n" .. (proc.stderr or ""), vim.log.levels.ERROR)
      end)
    end
    cache = { specs = specs, at = vim.uv.now() }
    vim.schedule(function() cb(specs) end)
  end)
end

--- Pick a kernel with vim.ui.select (telescope); `cb(name)` or `cb(nil)` when cancelled.
function M.pick(cb)
  M.kernelspecs(function(specs)
    local names = vim.tbl_keys(specs)
    table.sort(names)
    if #names == 0 then
      vim.notify("Notebook: no Jupyter kernels registered (try <leader>kk in a venv)", vim.log.levels.WARN)
      cb(nil)
      return
    end
    vim.ui.select(names, {
      prompt = "Jupyter kernel",
      format_item = function(name)
        local s = specs[name]
        return string.format("%s  (%s · %s)", s.display_name, s.language, name)
      end,
    }, cb)
  end)
end

--- True when molten has a kernel attached to `buf` (or the current buffer).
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

--- <leader>ki: choose a kernel and initialise it for this buffer.
function M.init()
  M.pick(function(name)
    if name then
      vim.cmd.MoltenInit(name)
    end
  end)
end

--- <leader>ks: replace the buffer's kernel (outputs are kept; MoltenRestart! clears them).
function M.switch()
  if M.initialized() then
    vim.cmd.MoltenDeinit()
  end
  M.init()
end

--- Kernel name derived from a venv path: its basename, or the parent dir's
--- name for the conventional `.venv` / `venv`, sanitised to [a-z0-9._-].
function M.venv_kernel_name(venv)
  local name = vim.fn.fnamemodify(venv, ":t")
  if name == ".venv" or name == "venv" then
    name = vim.fn.fnamemodify(venv, ":h:t")
  end
  return (name:lower():gsub("[^%w%._%-]", "-"))
end

--- <leader>kk: register $VIRTUAL_ENV as a user kernelspec so project deps import.
function M.register_venv()
  local venv = vim.env.VIRTUAL_ENV
  if not venv or venv == "" then
    vim.notify("Notebook: no active $VIRTUAL_ENV — activate the project venv first", vim.log.levels.WARN)
    return
  end
  local python = venv .. "/bin/python"
  local name = M.venv_kernel_name(venv)
  vim.system({ python, "-c", "import ipykernel" }, { text = true }, function(check)
    if check.code ~= 0 then
      vim.schedule(function()
        vim.notify(
          "Notebook: ipykernel is not installed in " .. venv .. "\n"
            .. "  uv add --dev ipykernel     (uv project)\n"
            .. "  uv pip install ipykernel   (plain venv)",
          vim.log.levels.ERROR
        )
      end)
      return
    end
    vim.system({
      python, "-m", "ipykernel", "install", "--user",
      "--name", name, "--display-name", "Python (" .. name .. ")",
    }, { text = true }, function(proc)
      vim.schedule(function()
        if proc.code == 0 then
          cache = { specs = nil, at = 0 }
          vim.notify("Notebook: registered kernel '" .. name .. "' (" .. python .. ")", vim.log.levels.INFO)
        else
          vim.notify("Notebook: ipykernel install failed:\n" .. (proc.stderr or ""), vim.log.levels.ERROR)
        end
      end)
    end)
  end)
end

local function ipynb_kernel_name(buf)
  local path = vim.api.nvim_buf_get_name(buf)
  if vim.fn.filereadable(path) ~= 1 then
    return nil
  end
  local ok, data = pcall(vim.json.decode, table.concat(vim.fn.readfile(path), "\n"))
  if ok and type(data) == "table" and type(data.metadata) == "table" and type(data.metadata.kernelspec) == "table" then
    return data.metadata.kernelspec.name
  end
  return nil
end

--- Choose a kernel without asking when possible:
--- notebook metadata → active $VIRTUAL_ENV → picker. Then import the outputs stored in the .ipynb.
--- Disable with `let g:notebook_auto_init = 0`.
function M.auto_init(buf)
  if vim.g.notebook_auto_init == false or vim.g.notebook_auto_init == 0 then
    return
  end
  if not vim.api.nvim_buf_is_valid(buf) or M.initialized(buf) then
    return
  end
  local wanted = ipynb_kernel_name(buf)
  local venv = vim.env.VIRTUAL_ENV
  local venv_name = venv and venv ~= "" and M.venv_kernel_name(venv) or nil
  M.kernelspecs(function(specs)
    if not vim.api.nvim_buf_is_valid(buf) then
      return
    end
    local function start(name)
      vim.api.nvim_buf_call(buf, function()
        vim.cmd.MoltenInit(name)
        -- Kernel start is async; import once molten reports the buffer initialised.
        local tries = 0
        local timer = vim.uv.new_timer()
        timer:start(300, 300, vim.schedule_wrap(function()
          tries = tries + 1
          local ready = vim.api.nvim_buf_is_valid(buf) and M.initialized(buf)
          if ready or tries > 50 or not vim.api.nvim_buf_is_valid(buf) then
            timer:stop()
            timer:close()
            if ready then
              vim.api.nvim_buf_call(buf, function() pcall(vim.cmd, "MoltenImportOutput") end)
            end
          end
        end))
      end)
    end
    if wanted and specs[wanted] then
      start(wanted)
    elseif venv_name and specs[venv_name] then
      start(venv_name)
    else
      M.pick(function(name)
        if name and vim.api.nvim_buf_is_valid(buf) then
          start(name)
        end
      end)
    end
  end)
end

return M
