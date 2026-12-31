-- Search in files that reopens where you left it: same text, results and
-- highlighted line, like VS Code's search panel. Ctrl-U clears the text.
local M = {}

function M.open()
  require("lazy").load({ plugins = { "telescope.nvim" } })
  local builtin = require("telescope.builtin")
  local cached = require("telescope.state").get_global_key("cached_pickers") or {}
  for index, picker in ipairs(cached) do
    if picker.prompt_title == "Live Grep" then
      return builtin.resume({ cache_index = index })
    end
  end
  builtin.live_grep({
    attach_mappings = function(_, map)
      map("i", "<C-u>", function(bufnr)
        require("telescope.actions.state").get_current_picker(bufnr):reset_prompt()
      end)
      return true
    end,
  })
end

return M
