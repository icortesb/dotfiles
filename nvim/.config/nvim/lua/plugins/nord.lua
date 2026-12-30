-- Paleta del wallpaper (hyprpanel/scripts/wallpaper-theme.py). {} o sin archivo = Nord.
local palette_file = vim.fn.expand("~/.local/state/wallpaper-theme/palette.json")

local function read_palette()
  local ok, p = pcall(function()
    return vim.json.decode(table.concat(vim.fn.readfile(palette_file), "\n"))
  end)
  return ok and p.bg and p or nil
end

local nord_colors -- copia de los colores originales: on_colors modifica la tabla del plugin
local function on_colors(c)
  nord_colors = nord_colors or vim.deepcopy(c)
  for group, value in pairs(vim.deepcopy(nord_colors)) do
    c[group] = value
  end
  local p = read_palette()
  require("nord.colors").default_bg = p and p.bg or nord_colors.polar_night.origin
  if not p then
    return
  end
  c.polar_night =
    { origin = p.bg, bright = p.surface, brighter = p.overlay, brightest = p.dim, light = p.muted }
  c.snow_storm.origin = p.fg
  c.snow_storm.brighter = p.fg
  c.snow_storm.brightest = p.fg
  c.frost =
    { polar_water = p.accent_soft, ice = p.accent, artic_water = p.accent2, artic_ocean = p.accent_dim }
end

return {
  {
    "gbprod/nord.nvim",
    lazy = false,
    priority = 1000,
    opts = {
      transparent = false, -- true si querés ver el fondo de la terminal
      terminal_colors = true, -- usar los colores del tema en la terminal integrada
      diff = { mode = "bg" },
      borders = true,
      errors = { mode = "bg" },
      search = { theme = "vim" },
      styles = {
        -- mismos estilos que tenía oasis
        comments = { italic = true },
        keywords = { italic = true },
        functions = {},
        variables = {},
      },
      on_colors = on_colors,
    },
    config = function(_, opts)
      require("nord").setup(opts)
      vim.cmd.colorscheme("nord")
      -- repintar los nvim abiertos cuando cambia el wallpaper
      vim.uv.new_fs_poll():start(
        palette_file,
        1000,
        vim.schedule_wrap(function()
          if vim.g.colors_name == "nord" then
            vim.cmd.colorscheme("nord")
          end
        end)
      )
    end,
  },

  -- Que LazyVim sepa cuál es el tema por defecto
  {
    "LazyVim/LazyVim",
    opts = {
      colorscheme = "nord",
    },
  },

  -- Temas que trae LazyVim y no usamos
  { "folke/tokyonight.nvim", enabled = false },
  { "catppuccin/nvim", enabled = false },

  -- Disable Snacks scroll animation
  {
    "folke/snacks.nvim",
    opts = {
      scroll = { enabled = false },
    },
  },
}
