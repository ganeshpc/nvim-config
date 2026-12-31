-- Buffer tabs along the top, only as wide as the editor: not above the explorer,
-- the debug panels or Claude.

-- Titles for the tab bar above a side panel. Anything else gets a blank header.
local function panel_title(ft)
  if ft == "NvimTree" then
    return " Explorer"
  elseif ft == "claudecode" then
    return " Claude"
  elseif ft == "dap-repl" or ft:sub(1, 6) == "dapui_" then
    return " Debug"
  end
  return ""
end

-- The panels touching the tab bar, to the left and right of the files. Not
-- bufferline's own `offsets`: that misses the tree when splits nest deeper
-- (terminal open, then the Claude panel), and only finds the outermost panel,
-- while a debug session puts its own to the left of the explorer.
local function side_panels()
  local top, row = {}, math.huge
  for _, win in ipairs(vim.api.nvim_tabpage_list_wins(0)) do
    if vim.api.nvim_win_get_config(win).relative == "" then
      local buf = vim.api.nvim_win_get_buf(win)
      local pos = vim.api.nvim_win_get_position(win)
      row = math.min(row, pos[1])
      top[#top + 1] = {
        row = pos[1],
        col = pos[2],
        width = vim.api.nvim_win_get_width(win),
        ft = vim.bo[buf].filetype,
        panel = require("config.editor_window").is_side_panel(buf),
      }
    end
  end
  top = vim.tbl_filter(function(w) return w.row == row end, top)
  table.sort(top, function(a, b) return a.col < b.col end)

  local first, last
  for i, w in ipairs(top) do
    if not w.panel then
      first, last = first or i, i
    end
  end
  -- Only panels up there: leave the last one's width to the tabs.
  if not first then
    first, last = #top, #top
  end
  return vim.list_slice(top, 1, first - 1), vim.list_slice(top, last + 1)
end

local function header(panels, separator_first)
  local parts = {}
  for _, w in ipairs(panels) do
    local text = vim.fn.strcharpart(panel_title(w.ft), 0, w.width)
    local label = { text = text .. (" "):rep(w.width - #text), link = "NvimTreeNormal" }
    local separator = { text = "│", link = "BufferLineOffsetSeparator" }
    vim.list_extend(parts, separator_first and { separator, label } or { label, separator })
  end
  return parts
end

local function left_header()
  local left = side_panels()
  return header(left, false)
end

local function right_header()
  local _, right = side_panels()
  return header(right, true)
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
      custom_areas = { left = left_header, right = right_header },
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
