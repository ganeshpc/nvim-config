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
