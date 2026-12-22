local icons = require "utils.icons"
local colors

-- The palette follows 'background', so it is read again whenever the colorscheme loads.
local function load_colors()
  colors = require("tokyonight.colors").setup { style = vim.o.background == "light" and "day" or "night" }
end
load_colors()
vim.api.nvim_create_autocmd("ColorScheme", {
  group = vim.api.nvim_create_augroup("statusline_colors", { clear = true }),
  callback = load_colors,
})

-- lualine calls color functions on each draw, so they always use the current palette.
local function fg(get)
  return function()
    return { fg = get(colors) }
  end
end

return {
  branch = {
    "branch",
    separator = "",
    icon = icons.git.Branch,
  },
  diff = {
    "diff",
    symbols = {
      added = icons.git.added,
      modified = icons.git.modified,
      removed = icons.git.removed,
    },
    diff_color = {
      added = fg(function(c)
        return c.git.add
      end),
      modified = fg(function(c)
        return c.git.change
      end),
      removed = fg(function(c)
        return c.git.delete
      end),
    },
    source = function()
      local gitsigns = vim.b.gitsigns_status_dict
      if gitsigns then
        return {
          added = gitsigns.added,
          modified = gitsigns.changed,
          removed = gitsigns.removed,
        }
      end
    end,
    draw_empty = true,
  },
  filetype = { "filetype", icon_only = true, separator = "", padding = { left = 1, right = 0 } },
  filename = {
    "filename",
    file_status = false,
    path = 3,
    padding = { left = 1, right = 0 },
  },
  diagnostics = {
    "diagnostics",
    symbols = {
      error = icons.diagnostics.Error,
      warn = icons.diagnostics.Warning,
      info = icons.diagnostics.Information,
      hint = icons.diagnostics.Information,
    },
    diagnostic_color = {
      error = fg(function(c)
        return c.red
      end),
      warn = fg(function(c)
        return c.yellow
      end),
      hint = fg(function(c)
        return c.green
      end),
      info = fg(function(c)
        return c.blue
      end),
    },
  },
  noice_command = {
    function()
      return require("noice").api.status.command.get()
    end,
    cond = function()
      return package.loaded["noice"] and require("noice").api.status.command.has()
    end,
    color = fg(function(c)
      return c.magenta
    end),
  },
  noice_mode = {
    function()
      return require("noice").api.status.mode.get()
    end,
    cond = function()
      return package.loaded["noice"] and require("noice").api.status.mode.has()
    end,
    color = fg(function(c)
      return c.orange
    end),
  },
  shift_width = {
    function()
      local shiftwidth = vim.api.nvim_buf_get_option(0, "shiftwidth")
      return "_" .. shiftwidth
    end,
    padding = 1,
  },
  progress = { "progress" },
  location = { "location" },
  mode = {
    "mode",
    color = function()
      -- auto change color according to neovims mode
      local mode_color = {
        n = colors.blue,
        i = colors.green,
        v = colors.magenta,
        [""] = colors.magenta,
        V = colors.magenta,
        c = colors.magenta2,
        no = colors.red,
        s = colors.orange,
        S = colors.orange,
        [""] = colors.orange,
        ic = colors.yellow,
        R = colors.magenta,
        Rv = colors.magenta,
        cv = colors.red,
        ce = colors.red,
        r = colors.cyan,
        rm = colors.cyan,
        ["r?"] = colors.cyan,
        ["!"] = colors.red,
        t = colors.red,
      }
      return { fg = mode_color[vim.fn.mode()] }
    end,
  },
}
