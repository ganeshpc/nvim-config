-- Space Tab: a small list of the open files, last used first, like VS Code's
-- Ctrl-Tab. The current file is left out, so Enter goes straight to the previous one.
-- j/k or Tab/Shift-Tab move, Enter opens, Esc cancels, i starts filtering by name.

local M = {}

function M.pick()
  require("lazy").load({ plugins = { "telescope.nvim" } })
  local actions = require("telescope.actions")
  require("telescope.builtin").buffers(require("telescope.themes").get_dropdown({
    prompt_title = "Open files",
    initial_mode = "normal",
    previewer = false,
    ignore_current_buffer = true,
    sort_mru = true,
    -- Last-used times are whole seconds. This keeps the previous file first
    -- when switching faster than that.
    sort_lastused = true,
    path_display = { "filename_first" },
    attach_mappings = function(_, map)
      map({ "n", "i" }, "<Tab>", actions.move_selection_next)
      map({ "n", "i" }, "<S-Tab>", actions.move_selection_previous)
      return true
    end,
  }))
end

return M
