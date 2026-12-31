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
    local actions = require("telescope.actions")
    local opts = {
      defaults = {
        sorting_strategy = "ascending",
        -- Kept so search in files can reopen the last search (config/search.lua).
        cache_picker = { num_pickers = 10 },
        layout_config = { prompt_position = "top" },
        -- Opened from the explorer or a panel: go straight to the editor, so a
        -- search result keeps its line.
        get_selection_window = function()
          return require("config.editor_window").for_picker()
        end,
        -- Insert-mode Esc normally only leaves insert mode, so the picker stays
        -- open until a second Esc. One Esc closes it, like VS Code.
        mappings = {
          i = {
            ["<esc>"] = actions.close,
          },
        },
      },
    }
    -- File results ask nvim-web-devicons for a glyph. Skip that without a Nerd Font.
    if not vim.g.have_nerd_font then
      opts.pickers = {}
      for name, value in pairs(require("telescope.builtin")) do
        if type(value) == "function" then
          opts.pickers[name] = { disable_devicons = true }
        end
      end
    end
    -- Prompt at the top, like VS Code's quick open.
    telescope.setup(opts)
    pcall(telescope.load_extension, "fzf")
  end,
}
