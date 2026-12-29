-- Status line
local cc_status = { active = 0, adapter = nil, frame = 1 }
local cc_frames = { "⠋", "⠙", "⠹", "⠸", "⠼", "⠴", "⠦", "⠧", "⠇", "⠏" }

vim.api.nvim_create_autocmd("User", {
  group = vim.api.nvim_create_augroup("UserCodeCompanionStatus", { clear = true }),
  pattern = { "CodeCompanionRequestStarted", "CodeCompanionRequestFinished" },
  callback = function(ev)
    if ev.match == "CodeCompanionRequestStarted" then
      cc_status.active = cc_status.active + 1
      local adapter = ev.data and ev.data.adapter
      cc_status.adapter = adapter and (adapter.formatted_name or adapter.name) or "AI"
    else
      cc_status.active = math.max(0, cc_status.active - 1)
      if cc_status.active == 0 then
        cc_status.adapter = nil
      end
    end
  end,
})

return {
  -- https://github.com/nvim-lualine/lualine.nvim
  'nvim-lualine/lualine.nvim',
  event = 'VeryLazy',
  dependencies = {
    -- https://github.com/nvim-tree/nvim-web-devicons
    'nvim-tree/nvim-web-devicons', -- fancy icons
  },
  opts = {
    options = {
      -- For more themes, see https://github.com/nvim-lualine/lualine.nvim/blob/master/THEMES.md
      theme = "auto", -- follow the active colorscheme instead of a hardcoded one
    },
    sections = {
      lualine_x = {
        {
          -- aiswarm task counts: reads the plugin's cached store only when it is already loaded,
          -- so redraws never trigger lazy-loading, subprocesses or file reads.
          function()
            local ok, aiswarm = pcall(function() return package.loaded["aiswarm"] end)
            if not ok or not aiswarm then return "" end
            return aiswarm.statusline()
          end,
          cond = function() return package.loaded["aiswarm"] ~= nil end,
          on_click = function() if package.loaded["aiswarm"] then require("aiswarm").open() end end,
        },
        {
          -- CodeCompanion active request spinner: driven strictly by passive User
          -- autocmds and package.loaded so redraws never force-load codecompanion.
          function()
            cc_status.frame = (cc_status.frame % #cc_frames) + 1
            return string.format("󰚩 %s %s", cc_status.adapter or "AI", cc_frames[cc_status.frame])
          end,
          cond = function()
            return package.loaded["codecompanion"] ~= nil and cc_status.active > 0
          end,
        },
        "encoding", "fileformat", "filetype",
      },
      lualine_c = {
        {
          -- Customize the filename part of lualine to be parent/filename
          'filename',
          file_status = true,      -- Displays file status (readonly status, modified status)
          newfile_status = false,  -- Display new file status (new file means no write after created)
          path = 4,                -- 0: Just the filename
                                   -- 1: Relative path
                                   -- 2: Absolute path
                                   -- 3: Absolute path, with tilde as the home directory
                                   -- 4: Filename and parent dir, with tilde as the home directory
          symbols = {
            modified = '[+]',      -- Text to show when the file is modified.
            readonly = '[-]',      -- Text to show when the file is non-modifiable or readonly.
          }
        }
      }
    }
  }
}

