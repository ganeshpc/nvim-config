-- Editor settings. Leader is set here, before lazy.nvim, so plugin mappings use Space.
vim.g.mapleader = " "
vim.g.maplocalleader = "\\"

-- Nvim-tree replaces netrw. These must be set before netrw loads.
vim.g.loaded_netrw = 1
vim.g.loaded_netrwPlugin = 1

-- Markdown ftplugin otherwise forces 4-space indent.
vim.g.markdown_recommended_style = 0

-- Format-on-save toggle (conform.nvim reads this). <leader>uf flips it.
vim.g.format_on_save = true

-- File icons (the private-use glyphs from a Nerd Font).
-- Ghostty, kitty, and WezTerm draw those symbols themselves, so icons are on.
-- Terminal.app, iTerm2, and tmux do not. NVIM_NERD_FONT=1 or 0 overrides this.
-- To get icons in Terminal.app: install a Nerd Font, pick it in the Terminal
-- profile, and set NVIM_NERD_FONT=1.
local function detect_nerd_font()
  local override = vim.env.NVIM_NERD_FONT
  if override == "1" then
    return true
  end
  if override == "0" then
    return false
  end
  local program = (vim.env.TERM_PROGRAM or ""):lower()
  -- tmux reports TERM_PROGRAM=tmux. It does not bundle a Nerd Font.
  if program == "tmux" then
    return false
  end
  if program == "ghostty" or program == "kitty" or program == "wezterm" then
    return true
  end
  local term = (vim.env.TERM or ""):lower()
  return term:find("ghostty", 1, true) ~= nil
    or term:find("kitty", 1, true) ~= nil
    or term:find("wezterm", 1, true) ~= nil
end
vim.g.have_nerd_font = detect_nerd_font()

local opt = vim.opt

-- 2-space indent, matching the previous init.lua.
opt.expandtab = true
opt.tabstop = 2
opt.softtabstop = 2
opt.shiftwidth = 2
opt.smartindent = true
opt.shiftround = true

-- VS Code-style chrome: absolute line numbers, a sign column that doesn't jump,
-- the current line highlighted, and the cursor kept off the window edge.
opt.number = true
opt.relativenumber = false
opt.signcolumn = "yes"
opt.cursorline = true
opt.scrolloff = 8
opt.sidescrolloff = 8
opt.numberwidth = 4
opt.showmode = false
opt.laststatus = 3
opt.cmdheight = 1
opt.pumheight = 12

-- Splits open to the right and below, like VS Code's editor groups.
opt.splitright = true
opt.splitbelow = true
opt.splitkeep = "screen"

-- Mouse, true color, and the system clipboard (pbcopy / pbpaste on macOS).
opt.mouse = "a"
-- Lines (ver) and columns (hor) per wheel tick. Neovim's default is ver:3,hor:6.
opt.mousescroll = "ver:2,hor:6"
opt.termguicolors = true
opt.clipboard = "unnamedplus"
opt.winborder = "rounded"

-- Persistent undo, no swap files, no backup files beside the source.
opt.undofile = true
opt.swapfile = false
opt.backup = false
opt.writebackup = false

-- Smart case: /foo matches any case, /Foo is case-sensitive.
opt.ignorecase = true
opt.smartcase = true
opt.incsearch = true
opt.hlsearch = true
opt.inccommand = "split"

-- Shorter waits so diagnostics and which-key pop up promptly.
opt.updatetime = 300
opt.timeoutlen = 500

opt.wrap = false
opt.smoothscroll = true
opt.confirm = true
opt.completeopt = { "menu", "menuone", "noselect" }
opt.shortmess:append("cI")
opt.fillchars:append({ eob = " " })
opt.background = "dark"
