-- Closing a file shows the previously opened one, like closing a tab in VS Code.
-- Without this, closing the only file window hands the cursor to the explorer
-- or the terminal. WinClosed covers every way to close: :q, :wq, :bd, Ctrl-W c,
-- and the x on a buffer tab.
local M = {}

-- Order in which buffers were last entered. `lastused` only counts seconds.
local entered, tick = {}, 0

local function is_file(buf)
  return vim.bo[buf].buftype == "" and vim.bo[buf].filetype ~= "NvimTree"
end

local function previous_file(closing)
  -- Nothing was entered yet right after a session restore. The session does
  -- bring back the alternate file, so that one wins over the other unvisited ones.
  local alternate = vim.fn.bufnr("#")
  local function rank(buf)
    return entered[buf] or (buf == alternate and 0.5 or 0)
  end
  local best
  for _, buf in ipairs(vim.api.nvim_list_bufs()) do
    if buf ~= closing and vim.bo[buf].buflisted and is_file(buf)
      and vim.api.nvim_buf_get_name(buf) ~= ""
      and (not best or rank(buf) > rank(best)) then
      best = buf
    end
  end
  return best
end

local function on_win_closed(ev)
  local win = tonumber(ev.match)
  if vim.v.exiting ~= vim.NIL or not win or not vim.api.nvim_win_is_valid(win)
    or vim.api.nvim_win_get_config(win).relative ~= ""
    or vim.api.nvim_win_get_tabpage(win) ~= vim.api.nvim_get_current_tabpage() then
    return
  end
  local buf = vim.api.nvim_win_get_buf(win)
  if not is_file(buf) then
    return
  end

  -- Only when the explorer or a terminal would be left without a file next to it.
  local has_side_window = false
  for _, other in ipairs(vim.api.nvim_tabpage_list_wins(0)) do
    if other ~= win and vim.api.nvim_win_get_config(other).relative == "" then
      local other_buf = vim.api.nvim_win_get_buf(other)
      if is_file(other_buf) then
        return
      end
      has_side_window = has_side_window or vim.bo[other_buf].filetype == "NvimTree"
        or vim.bo[other_buf].buftype == "terminal"
    end
  end
  local previous = has_side_window and previous_file(buf)
  if not previous then
    return
  end

  -- Take over the closing window's place, so the rest of the layout stays put.
  local focus = win == vim.api.nvim_get_current_win()
  vim.api.nvim_open_win(previous, focus, { split = "right", win = win })

  -- :q only closes the window. Drop the file's tab too, or the next :q would
  -- bring it straight back. Unsaved files stay.
  vim.schedule(function()
    if vim.api.nvim_buf_is_valid(buf) and vim.bo[buf].buflisted
      and not vim.bo[buf].modified and #vim.fn.win_findbuf(buf) == 0 then
      vim.api.nvim_buf_delete(buf, {})
    end
  end)
end

function M.setup()
  local group = vim.api.nvim_create_augroup("close_to_previous_file", { clear = true })
  vim.api.nvim_create_autocmd("BufEnter", {
    group = group,
    callback = function(ev)
      tick = tick + 1
      entered[ev.buf] = tick
    end,
  })
  -- nested: a file restored by the session loads here for the first time, and
  -- needs its own autocmds for highlighting and LSP.
  vim.api.nvim_create_autocmd("WinClosed", { group = group, nested = true, callback = on_win_closed })
end

return M
