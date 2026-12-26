-- Integrated terminal at the bottom. Keys: Ctrl-` and Ctrl-\ (lua/config/keymaps.lua).
return {
  "akinsho/toggleterm.nvim",
  cmd = { "ToggleTerm", "ToggleTermToggleAll" },
  opts = {
    direction = "horizontal",
    size = 15,
    shade_terminals = true,
    start_in_insert = true,
    -- Don't restore the mode you left in: that schedules a stopinsert which
    -- beats the "always enter terminal mode on focus" autocmd (config/autocmds.lua).
    persist_mode = false,
    persist_size = true,
  },
}
