-- Cells and notebook files.

local M = {}

--- Row (0-based, exclusive) after which a new cell goes: the end of the fenced
--- block under the cursor, else the current line.
local function insertion_row()
  local ok, node = pcall(vim.treesitter.get_node, { ignore_injections = true })
  while ok and node do
    if node:type() == "fenced_code_block" then
      local end_row, end_col = node:end_()
      return end_col == 0 and end_row or end_row + 1
    end
    node = node:parent()
  end
  return vim.api.nvim_win_get_cursor(0)[1]
end

--- <leader>kc / <leader>km: insert an empty code ("python") or markdown cell
--- below the current cell and start editing it.
function M.new_cell(kind)
  local row = insertion_row()
  if kind == "markdown" then
    vim.api.nvim_buf_set_lines(0, row, row, false, { "", "" })
    vim.api.nvim_win_set_cursor(0, { row + 2, 0 })
  else
    vim.api.nvim_buf_set_lines(0, row, row, false, { "", "```" .. (kind or "python"), "", "```" })
    vim.api.nvim_win_set_cursor(0, { row + 3, 0 })
  end
  vim.cmd.startinsert()
end

local NEW_NOTEBOOK = table.concat({
  "{",
  ' "cells": [],',
  ' "metadata": {',
  '  "kernelspec": {"display_name": "Python 3", "language": "python", "name": "python3"},',
  '  "language_info": {"name": "python"}',
  " },",
  ' "nbformat": 4,',
  ' "nbformat_minor": 5',
  "}",
  "",
}, "\n")

--- :NewNotebook {path} / <leader>kn: write a minimal empty nbformat-4 notebook and open it.
function M.new_notebook(path)
  if not path or path == "" then
    vim.notify("Notebook: path required", vim.log.levels.WARN)
    return
  end
  path = vim.fn.fnamemodify(vim.fn.expand(path), ":p")
  if not path:match("%.ipynb$") then
    path = path .. ".ipynb"
  end
  if vim.uv.fs_stat(path) then
    vim.notify("Notebook: " .. path .. " already exists", vim.log.levels.ERROR)
    return
  end
  vim.fn.mkdir(vim.fn.fnamemodify(path, ":h"), "p")
  local f = assert(io.open(path, "w"))
  f:write(NEW_NOTEBOOK)
  f:close()
  vim.cmd.edit(path)
end

return M
