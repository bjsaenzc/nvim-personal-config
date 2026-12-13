return {
  "mistweaverco/kulala.nvim",
  -- Pinned to v5.3.4, the last release before the "kulala-core" rewrite
  -- (31e95b2, 2026-05-20). Later versions download a separate core binary and,
  -- from 2026-09-29, require a license token. v5.3.4 only needs curl.
  -- Don't run :Lazy update expecting this to move: change the commit on purpose.
  commit = "6656c9d332735ca6a27725e0fb45a1715c4372d9",
  ft = { "http", "rest" },
  init = function()
    vim.g.kulala_disable_default_mappings = true
  end,
  config = function(_, opts)
    require("kulala").setup(opts)
    vim.api.nvim_create_autocmd("WinEnter", {
      callback = function()
        local buf = vim.api.nvim_get_current_buf()
        if vim.api.nvim_get_option_value("filetype", { buf = buf }) == "kulala_ui" then
          vim.schedule(function()
            local win = vim.api.nvim_get_current_win()
            vim.api.nvim_set_option_value("number", true, { win = win })
            vim.api.nvim_set_option_value("relativenumber", true, { win = win })
          end)
        end
      end,
    })
  end,
  opts = {
    ui = {
      number = true,
      max_request_size = 10 * 1024 * 1024, -- 10MB
      max_response_size = 20 * 1024 * 1024, -- 20MB, adjust as needed
    },
  },
}
