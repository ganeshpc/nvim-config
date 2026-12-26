-- Bootstrap lazy.nvim
local lazypath = vim.fn.stdpath("data") .. "/lazy/lazy.nvim"
if not (vim.uv or vim.loop).fs_stat(lazypath) then
  local lazyrepo = "https://github.com/folke/lazy.nvim.git"
  local out = vim.fn.system({ "git", "clone", "--filter=blob:none", "--branch=stable", lazyrepo, lazypath })
  if vim.v.shell_error ~= 0 then
    vim.api.nvim_echo({
      { "Failed to clone lazy.nvim:\n", "ErrorMsg" },
      { out, "WarningMsg" },
      { "\nPress any key to exit..." },
    }, true, {})
    vim.fn.getchar()
    os.exit(1)
  end
end
vim.opt.rtp:prepend(lazypath)

-- Leader is set in config/options.lua, which init.lua loads before this file.
local lazy_opts = {
  spec = {
    { import = "plugins" },
  },
  install = { colorscheme = { "vscode", "habamax" } },
  -- No update nag on startup. Run :Lazy check when you want it.
  checker = { enabled = false },
  change_detection = { notify = false },
  -- No plugin here is a luarocks package. Leaving this on makes :checkhealth
  -- report an error for a hererocks install we never use.
  rocks = { enabled = false },
  ui = { border = "rounded" },
  performance = {
    rtp = {
      disabled_plugins = { "gzip", "tarPlugin", "tohtml", "tutor", "zipPlugin" },
    },
  },
}
-- :Lazy's sidebar icons are Nerd Font glyphs. Letters still say what each row is.
if not vim.g.have_nerd_font then
  lazy_opts.ui.icons = {
    cmd = ">",
    config = "*",
    debug = "*",
    event = "*",
    favorite = "*",
    ft = "f",
    init = "*",
    import = ">",
    keys = "k",
    lazy = "z",
    loaded = "*",
    not_loaded = "o",
    plugin = "p",
    runtime = "r",
    require = "?",
    source = "s",
    start = ">",
    task = "+",
    list = { "*", ">", "+", "-" },
  }
end
require("lazy").setup(lazy_opts)
