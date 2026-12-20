-- Start (or attach to) jdtls for this Java buffer (P3-04).
-- Each project gets its own workspace dir so indexes never bleed across projects.

local ok, jdtls = pcall(require, "jdtls")
if not ok then
  return -- plugin not installed yet (first sync)
end

local jdtls_bin = vim.fn.stdpath("data") .. "/mason/bin/jdtls"
if vim.fn.executable(jdtls_bin) ~= 1 then
  vim.notify_once(
    "jdtls binary not found at " .. jdtls_bin .. " — run :MasonToolsInstallSync",
    vim.log.levels.WARN,
    { title = "nvim-jdtls" }
  )
  return
end

local root = vim.fs.root(0, { "gradlew", "mvnw", "pom.xml", "build.gradle", ".git" })
if not root then
  return -- scratch/single files: skip jdtls rather than index $HOME
end

-- Unique, stable workspace per project: name + short hash of the full path
local project_name = vim.fn.fnamemodify(root, ":p:h:t")
local workspace = vim.fn.stdpath("data")
  .. "/jdtls-workspaces/"
  .. project_name .. "-" .. vim.fn.sha256(root):sub(1, 8)

local ok_blink, blink = pcall(require, "blink.cmp")
local capabilities = ok_blink and blink.get_lsp_capabilities() or nil

jdtls.start_or_attach({
  cmd = {
    jdtls_bin,
    "-data", workspace,
  },
  root_dir = root,
  capabilities = capabilities,
  settings = {
    java = {},
  },
})
