-- Buffer tabs along the top, starting where the editor starts, not above the explorer.

-- The "Explorer" header above the sidebar. Not bufferline's own `offsets`: that
-- misses the tree when splits nest deeper (terminal open, then the Claude panel),
-- and the tabs jump left over the explorer. Here we look for the window itself.
local function explorer_header()
  for _, win in ipairs(vim.api.nvim_tabpage_list_wins(0)) do
    local buf = vim.api.nvim_win_get_buf(win)
    if vim.bo[buf].filetype == "NvimTree"
      and vim.api.nvim_win_get_config(win).relative == ""
      and vim.api.nvim_win_get_position(win)[2] == 0 then
      local width = vim.api.nvim_win_get_width(win)
      if width >= vim.o.columns then
        return
      end
      local text = vim.fn.strcharpart(" Explorer", 0, width)
      return {
        { text = text .. (" "):rep(width - #text), link = "NvimTreeNormal" },
        { text = "│", link = "BufferLineOffsetSeparator" },
      }
    end
  end
end

return {
  "akinsho/bufferline.nvim",
  event = "VeryLazy",
  dependencies = { "nvim-tree/nvim-web-devicons" },
  cmd = { "BufferLineCycleNext", "BufferLineCyclePrev" },
  opts = function()
    local options = {
      mode = "buffers",
      diagnostics = "nvim_lsp",
      separator_style = "thin",
      always_show_bufferline = true,
      show_buffer_close_icons = true,
      show_close_icon = false,
      custom_areas = { left = explorer_header },
    }
    -- File-type and close glyphs are private-use. "x" and "<" are not.
    if not vim.g.have_nerd_font then
      options.show_buffer_icons = false
      options.buffer_close_icon = "x"
      options.left_trunc_marker = "<"
      options.right_trunc_marker = ">"
    end
    return { options = options }
  end,
}
