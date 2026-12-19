-- Fuzzy finder. Keys live in lua/config/keymaps.lua:
-- <C-p> / <leader>ff files, <leader>fg grep, <leader>fb buffers,
-- <leader>fh help, <leader>fr recent, <C-S-p> command palette, <C-S-f> search.
return {
  "nvim-telescope/telescope.nvim",
  branch = "master",
  cmd = "Telescope",
  dependencies = {
    "nvim-lua/plenary.nvim",
    { "nvim-telescope/telescope-fzf-native.nvim", build = "make" },
  },
  config = function()
    local telescope = require("telescope")
    -- Prompt at the top, like VS Code's quick open.
    telescope.setup({
      defaults = {
        sorting_strategy = "ascending",
        layout_config = { prompt_position = "top" },
      },
    })
    pcall(telescope.load_extension, "fzf")
  end,
}
