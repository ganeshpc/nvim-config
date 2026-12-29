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

-- The x on a tab, or a right-click. Bufferline's default is "bdelete!", which
-- drops unsaved changes without asking.
local function close_tab(buf)
  -- Scheduled: the question cannot be shown from inside the click.
  vim.schedule(function()
    if not vim.api.nvim_buf_is_valid(buf) then
      return
    end
    if vim.bo[buf].modified then
      local name = vim.fn.fnamemodify(vim.api.nvim_buf_get_name(buf), ":t")
      local answer = vim.fn.confirm(
        ("Save changes to %s?"):format(name ~= "" and name or "Untitled"),
        "&Save\n&Don't save\n&Cancel", 1, "Question")
      if answer == 1 then
        local saved, err = pcall(vim.api.nvim_buf_call, buf, function()
          vim.cmd("silent write")
        end)
        if not saved then
          local reason = tostring(err):match("E%d+:[^\n]*") or "unknown error"
          vim.notify("Not closed, saving failed: " .. reason, vim.log.levels.ERROR)
        end
        -- Also still modified when "write anyway?" on a read-only file got a no.
        if vim.bo[buf].modified then
          return
        end
      elseif answer ~= 2 then
        return
      end
    end
    vim.cmd.bdelete({ buf, bang = true })
    require("bufferline.ui").refresh()
  end)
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
      -- Scheduled: the tab bar does not redraw correctly from inside the click.
      -- The focused window is often a panel; open the file in the editor.
      left_mouse_command = function(buf)
        vim.schedule(function()
          if vim.api.nvim_buf_is_valid(buf) then
            require("config.editor_window").open(buf)
            require("bufferline.ui").refresh()
          end
        end)
      end,
      close_command = close_tab,
      right_mouse_command = close_tab,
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
