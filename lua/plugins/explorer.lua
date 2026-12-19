-- File explorer on the left: icons (nvim-web-devicons) and git status.
-- Toggle with Ctrl-B, focus with Ctrl-Shift-E (see lua/config/keymaps.lua).
return {
  "nvim-tree/nvim-tree.lua",
  dependencies = { "nvim-tree/nvim-web-devicons" },
  cmd = { "NvimTreeToggle", "NvimTreeFocus", "NvimTreeFindFile" },
  opts = {
    view = { width = 32, side = "left" },
    hijack_netrw = true,
    git = { enable = true },
    renderer = {
      group_empty = true,
      icons = { show = { git = true, file = true, folder = true, folder_arrow = true } },
    },
    update_focused_file = { enable = true },
    filters = { dotfiles = false },
    actions = { open_file = { quit_on_open = false } },
  },
}
