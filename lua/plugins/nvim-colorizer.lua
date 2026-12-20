return {
  "catgoose/nvim-colorizer.lua", -- Maintained successor to NvChad/nvim-colorizer.lua
  event = "BufReadPre",
  opts = {
    filetypes = {
      "*",
      css = { names = true },
      scss = { names = true },
      sass = { names = true },
      less = { names = true },
      html = { names = true },
    },
    user_default_options = {
      RGB = true,          -- #RGB hex codes
      RRGGBB = true,       -- #RRGGBB hex codes
      names = false,       -- Disable English color words in code/docs; enabled for CSS/HTML above
      RRGGBBAA = false,    -- #RRGGBBAA hex codes
      AARRGGBB = false,    -- 0xAARRGGBB hex codes
      rgb_fn = true,       -- CSS rgb() and rgba() functions
      hsl_fn = true,       -- CSS hsl() and hsla() functions
      css = false,         -- Avoid re-enabling `names` globally
      css_fn = true,       -- Enable all CSS functions: rgb_fn, hsl_fn
      mode = "background", -- Display mode: foreground | background | virtualtext
      tailwind = true,     -- Enable tailwind colors
      sass = { enable = true, parsers = { "css" } },
    },
  },
}
