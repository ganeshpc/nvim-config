-- File explorer on the left: icons (nvim-web-devicons) and git status.
-- Toggle with Ctrl-B, focus with Ctrl-Shift-E (see lua/config/keymaps.lua).
return {
  "nvim-tree/nvim-tree.lua",
  dependencies = { "nvim-tree/nvim-web-devicons" },
  cmd = { "NvimTreeToggle", "NvimTreeFocus", "NvimTreeFindFile" },
  opts = {
    -- Keep the default keys, and add VS Code-style single click:
    -- one click opens a file or expands/collapses a folder.
    on_attach = function(bufnr)
      local api = require("nvim-tree.api")
      api.config.mappings.default_on_attach(bufnr)
      vim.keymap.set("n", "<LeftRelease>", function()
        -- Only act when the click landed inside the tree (not e.g. a window-border drag).
        local pos = vim.fn.getmousepos()
        if pos.winid == vim.api.nvim_get_current_win() and pos.line > 0 then
          api.node.open.edit()
        end
      end, { buffer = bufnr, noremap = true, silent = true, nowait = true, desc = "nvim-tree: Open (single click)" })
    end,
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
