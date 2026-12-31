-- Click left of the code (sign column or line number) to toggle a breakpoint,
-- like VS Code's gutter. The cursor and focus stay where they are.
local M = {}

-- Window and line under the mouse, when it is on the gutter of a file.
local function gutter_target()
  local pos = vim.fn.getmousepos()
  local win = pos.winid
  -- line is 0 on the window bar, status line and separators.
  if win == 0 or pos.line == 0 or not vim.api.nvim_win_is_valid(win) then
    return
  end
  local info = vim.fn.getwininfo(win)[1]
  local buf = info.bufnr
  if pos.wincol > info.textoff or vim.bo[buf].buftype ~= "" or vim.bo[buf].filetype == "NvimTree" then
    return
  end
  -- Below the end of the file, the reported line is the last one. Ignore that.
  if pos.line == vim.api.nvim_buf_line_count(buf) then
    local shown = vim.api.nvim_win_text_height(win, { start_row = info.topline - 1 }).all
    if pos.winrow - info.winbar > shown then
      return
    end
  end
  return win, pos.line
end

local function toggle(win, line)
  if not vim.api.nvim_win_is_valid(win) then
    return
  end
  require("lazy").load({ plugins = { "nvim-dap" } })
  -- toggle_breakpoint() works on the cursor line, and also updates a running session.
  vim.api.nvim_win_call(win, function()
    local view = vim.fn.winsaveview()
    vim.api.nvim_win_set_cursor(win, { line, 0 })
    require("dap").toggle_breakpoint()
    vim.fn.winrestview(view)
  end)
end

function M.setup()
  -- A quick second click arrives as <2-LeftMouse>, and so on up to 4.
  for _, key in ipairs({ "<LeftMouse>", "<2-LeftMouse>", "<3-LeftMouse>", "<4-LeftMouse>" }) do
    vim.keymap.set({ "n", "x", "i" }, key, function()
      -- The fold arrow sits in the gutter too. It toggles that fold and
      -- never a breakpoint, including the blank cells with no arrow.
      if require("config.folds").click() then
        return "<Ignore>"
      end
      local win, line = gutter_target()
      if not win then
        return key
      end
      -- An expression mapping may not change the window, so do it just after.
      vim.schedule(function()
        toggle(win, line)
      end)
      return "<Ignore>"
    end, { expr = true, desc = "Click (gutter: toggle breakpoint)" })
  end
end

return M
