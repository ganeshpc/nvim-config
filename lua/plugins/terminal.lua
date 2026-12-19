-- Integrated terminal at the bottom. Keys: Ctrl-` and Ctrl-\ (lua/config/keymaps.lua).
return {
  "akinsho/toggleterm.nvim",
  cmd = { "ToggleTerm", "ToggleTermToggleAll" },
  opts = {
    direction = "horizontal",
    size = 15,
    shade_terminals = true,
    start_in_insert = true,
    persist_size = true,
  },
}
