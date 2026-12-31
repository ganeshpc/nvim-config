-- Which window a file opens in. A side panel keeps its own buffer; the file
-- is shown in the editor and that window is focused, like VS Code.
--
-- Telescope, :edit and Ctrl-O change whatever window is current, then put the
-- cursor there after BufWinEnter. Doing the move inside that autocmd, before
-- Snacks and Trouble run, means their own guards find nothing to fix and the
-- cursor lands in the editor.

local M = {}

local last_file_win
local saved = {}
local busy = false

local function is_panel_buf(buf)
  if not vim.api.nvim_buf_is_valid(buf) then
    return false
  end
  local ft = vim.bo[buf].filetype
  -- NvimTree is not here. Its buffer is wiped when a file replaces it, and
  -- putting the file in the editor as well leaves the file in both windows.
  -- nvim-tree moves the file out and rebuilds itself.
  if ft == "claudecode" or ft == "toggleterm" or ft == "qf" or ft == "trouble"
    or ft == "help" or ft == "dap-repl" or vim.bo[buf].buftype == "quickfix" then
    return true
  end
  return ft:sub(1, 6) == "dapui_"
end

-- Also true for the explorer. The tab bar leaves these windows out.
function M.is_side_panel(buf)
  return is_panel_buf(buf) or vim.bo[buf].filetype == "NvimTree"
end

local function is_file_win(win)
  if not win or not vim.api.nvim_win_is_valid(win) or saved[win] then
    return false
  end
  if vim.api.nvim_win_get_tabpage(win) ~= vim.api.nvim_get_current_tabpage() then
    return false
  end
  if vim.api.nvim_win_get_config(win).relative ~= "" then
    return false
  end
  if vim.wo[win].previewwindow or vim.wo[win].diff or vim.wo[win].winfixbuf then
    return false
  end
  local buf = vim.api.nvim_win_get_buf(win)
  if vim.bo[buf].buftype ~= "" or vim.bo[buf].filetype == "NvimTree" or is_panel_buf(buf) then
    return false
  end
  return true
end

-- Focused file window, else the last one used, else any in this tab.
local function file_win(exclude)
  local candidates = { vim.api.nvim_get_current_win(), last_file_win }
  vim.list_extend(candidates, vim.api.nvim_tabpage_list_wins(0))
  for _, win in ipairs(candidates) do
    if win ~= exclude and is_file_win(win) then
      return win
    end
  end
end

local function real_file(buf)
  if not vim.api.nvim_buf_is_valid(buf) then
    return false
  end
  local bo = vim.bo[buf]
  if not bo.buflisted or bo.buftype ~= "" or is_panel_buf(buf) then
    return false
  end
  local name = vim.api.nvim_buf_get_name(buf)
  return name ~= "" and vim.fn.isdirectory(name) == 0
end

local function snapshot(win)
  if vim.api.nvim_win_get_config(win).relative ~= "" then
    return
  end
  local buf = vim.api.nvim_win_get_buf(win)
  if not is_panel_buf(buf) then
    return
  end
  saved[win] = {
    buf = buf,
    winfixheight = vim.wo[win].winfixheight,
    winfixwidth = vim.wo[win].winfixwidth,
    winbar = vim.wo[win].winbar,
    number = vim.wo[win].number,
    relativenumber = vim.wo[win].relativenumber,
    statusline = vim.api.nvim_get_option_value("statusline", { scope = "local", win = win }),
    quickfix_title = vim.w[win].quickfix_title,
  }
end

local function restore(win, state)
  local wo = vim.wo[win]
  wo.winfixheight = state.winfixheight
  wo.winfixwidth = state.winfixwidth
  wo.winbar = state.winbar
  wo.number = state.number
  wo.relativenumber = state.relativenumber
  vim.api.nvim_set_option_value("statusline", state.statusline, { scope = "local", win = win })
  if state.quickfix_title ~= nil then
    vim.w[win].quickfix_title = state.quickfix_title
  end
end

-- A new split copies the target's local options. A panel's winfixheight,
-- winbar or quickfix title must not stick to the editor.
local function normalize(win)
  local wo = vim.wo[win]
  wo.winfixheight = false
  wo.winfixwidth = false
  wo.winbar = ""
  wo.number = vim.o.number
  wo.relativenumber = vim.o.relativenumber
  wo.signcolumn = vim.o.signcolumn
  wo.cursorline = vim.o.cursorline
  wo.diff = false
  wo.previewwindow = false
  wo.winhighlight = ""
  pcall(vim.api.nvim_win_del_var, win, "quickfix_title")
end

local function create(buf)
  local split, target = "left", vim.api.nvim_get_current_win()
  for _, win in ipairs(vim.api.nvim_tabpage_list_wins(0)) do
    if vim.api.nvim_win_get_config(win).relative == ""
      and vim.bo[vim.api.nvim_win_get_buf(win)].filetype == "NvimTree" then
      split, target = "right", win
    end
  end
  local ok, editor = pcall(vim.api.nvim_open_win, buf, false, { split = split, win = target })
  if not ok or type(editor) ~= "number" or not vim.api.nvim_win_is_valid(editor) then
    return nil
  end
  normalize(editor)
  return editor
end

-- Focusing a terminal queues a startinsert, which would hit the file instead.
-- toggleterm queues its own later still, so check again 40ms on.
local function leave_insert()
  local function stop()
    if vim.bo.buftype ~= "terminal" and vim.api.nvim_get_mode().mode ~= "n" then
      vim.cmd.stopinsert()
    end
  end
  stop()
  vim.defer_fn(stop, 40)
end

-- A just-read file is inside open_buffer(), which puts the cursor back in the
-- panel after BufWinEnter. BufEnter runs before that, so the cursor Neovim
-- applies next, and Telescope's cursor after :edit, land in the editor.
local handled = {}

local function finish(editor, file_buf)
  vim.schedule(function()
    if editor and vim.api.nvim_win_is_valid(editor) and vim.api.nvim_buf_is_valid(file_buf)
      and vim.api.nvim_win_get_buf(editor) == file_buf then
      local cur = vim.api.nvim_get_current_win()
      local cur_buf = vim.api.nvim_win_get_buf(cur)
      -- open_buffer() puts the cursor back in the panel after BufWinEnter.
      if cur ~= editor and (saved[cur] or is_panel_buf(cur_buf)) then
        vim.api.nvim_set_current_win(editor)
      end
    end
    leave_insert()
    handled[file_buf] = nil
  end)
end

local function relocate(win, state, file_buf)
  if handled[file_buf] then
    return
  end
  busy = true
  local editor
  local ok = pcall(function()
    local height = vim.api.nvim_win_get_height(win)
    local width = vim.api.nvim_win_get_width(win)
    editor = file_win(win)
    local created = editor == nil
    if created then
      editor = create(file_buf)
    end
    if not editor then
      return
    end
    handled[file_buf] = true
    if not created then
      vim.api.nvim_win_set_buf(editor, file_buf)
    end
    -- The editor's own last position. Read it before the resize below:
    -- splitkeep=screen clamps the cursor (42 becomes 18) once this window
    -- is entered, and :edit then keeps that clamped line.
    local cursor = vim.api.nvim_win_get_cursor(editor)
    if vim.api.nvim_win_is_valid(win) and vim.api.nvim_win_get_buf(win) == file_buf
      and vim.api.nvim_buf_is_valid(state.buf) and state.buf ~= file_buf then
      pcall(vim.api.nvim_win_set_buf, win, state.buf)
      pcall(restore, win, state)
      if not created and vim.api.nvim_win_is_valid(win) then
        if vim.api.nvim_win_get_height(win) ~= height then
          pcall(vim.api.nvim_win_set_height, win, height)
        end
        if vim.api.nvim_win_get_width(win) ~= width then
          pcall(vim.api.nvim_win_set_width, win, width)
        end
      end
    end
    vim.api.nvim_set_current_win(editor)
    -- Put the editor position back. :edit from this panel would otherwise
    -- keep the panel's own remembered line, which is 1: the file was only
    -- here for the swap, before Neovim had applied the real line.
    -- Ctrl-O and Telescope set their line after this returns.
    pcall(vim.api.nvim_win_set_cursor, editor, cursor)
    if vim.api.nvim_get_mode().mode ~= "n" then
      vim.cmd.stopinsert()
    end
  end)
  busy = false
  if ok and editor then
    finish(editor, file_buf)
  else
    handled[file_buf] = nil
  end
end

local function consider(win, buf)
  if busy or not vim.api.nvim_win_is_valid(win) or vim.api.nvim_win_get_config(win).relative ~= "" then
    return
  end
  local state = saved[win]
  if not state then
    if is_panel_buf(buf) then
      snapshot(win)
    end
    return
  end
  if not real_file(buf) then
    if is_panel_buf(buf) then
      snapshot(win)
    else
      saved[win] = nil
    end
    return
  end
  relocate(win, state, buf)
end

-- For Telescope: the window a file should open in, 0 (the current one) when
-- there is no file window yet. The guard then makes one.
function M.for_picker()
  if vim.bo.buftype == "terminal" then
    vim.schedule(leave_insert)
  end
  return file_win(nil) or 0
end

function M.open(buf)
  if not vim.api.nvim_buf_is_valid(buf) then
    return
  end
  local win = file_win(nil)
  if not win then
    win = create(buf)
  end
  if not win then
    return
  end
  vim.api.nvim_set_current_win(win)
  if vim.api.nvim_win_get_buf(win) ~= buf then
    vim.api.nvim_win_set_buf(win, buf)
  end
  if vim.api.nvim_get_mode().mode ~= "n" then
    vim.cmd.stopinsert()
  end
end

function M.setup()
  local group = vim.api.nvim_create_augroup("editor_window", { clear = true })
  vim.api.nvim_create_autocmd("WinLeave", {
    group = group,
    callback = function()
      local win = vim.api.nvim_get_current_win()
      if is_file_win(win) then
        last_file_win = win
      end
    end,
  })
  vim.api.nvim_create_autocmd("WinClosed", {
    group = group,
    callback = function(ev)
      saved[tonumber(ev.match)] = nil
    end,
  })
  vim.api.nvim_create_autocmd("BufWinLeave", {
    group = group,
    callback = function(ev)
      if busy or not is_panel_buf(ev.buf) then
        return
      end
      local win = vim.api.nvim_get_current_win()
      if vim.api.nvim_win_get_buf(win) == ev.buf then
        snapshot(win)
      end
    end,
  })
  -- BufEnter is before open_buffer() restores the panel as the current window.
  -- BufWinEnter still covers a switch that never fires BufEnter. Both are
  -- registered at startup, so they run before Snacks and Trouble.
  vim.api.nvim_create_autocmd({ "BufEnter", "BufWinEnter" }, {
    group = group,
    callback = function(ev)
      local win = ev.win
      if not win or win == 0 or not vim.api.nvim_win_is_valid(win) then
        win = vim.api.nvim_get_current_win()
      end
      consider(win, ev.buf)
    end,
  })
end

return M
