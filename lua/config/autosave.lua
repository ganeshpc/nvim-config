-- Named files save about a second after the last edit, and right away when the
-- window is left, so a side process (the Claude terminal) sees a clean buffer.
-- A clean buffer is reloaded from disk. A dirty buffer is never written over a
-- file that changed underneath it, and never discarded to show that file.

local M = {}

local DEBOUNCE_MS = 1000
-- Backstop for the built-in file watcher: a missed event still shows up
-- within this long, including while a terminal window has focus.
local RELOAD_MS = 1000

local timers = {}
local warned = {}
local write_error = {}
local join_insert = {}
-- Last cursor and scroll for each window, taken while idle. A reload resets
-- both; BufReadPre is already too late to read them back.
local user_views = {}
local freeze_view = {}
local pending_restore = {}
local saving = false
local stopped = false

local group = vim.api.nvim_create_augroup("user_autosave", { clear = true })

local function signature(path)
  local st = vim.uv.fs_stat(path)
  if not st then
    return nil
  end
  return ("%d:%d:%d"):format(st.mtime.sec, st.mtime.nsec, st.size)
end

local function remember(buf)
  if not vim.api.nvim_buf_is_valid(buf) then
    return
  end
  local name = vim.api.nvim_buf_get_name(buf)
  vim.b[buf].autosave_name = name
  vim.b[buf].autosave_sig = signature(name) or false
end

local function git_message(name)
  local base = vim.fn.fnamemodify(name, ":t")
  return base == "COMMIT_EDITMSG" or base == "MERGE_MSG" or base == "TAG_EDITMSG" or base == "git-rebase-todo"
end

-- Ordinary named files only. Proposals are acwrite; writing one accepts it.
local function can_save(buf)
  if vim.g.autosave == false or saving then
    return false
  end
  if not vim.api.nvim_buf_is_loaded(buf) then
    return false
  end
  local bo = vim.bo[buf]
  if bo.buftype ~= "" or not bo.modifiable or bo.readonly or not bo.modified then
    return false
  end
  if bo.filetype == "gitcommit" or bo.filetype == "gitrebase" or vim.b[buf].claudecode_diff_tab_name then
    return false
  end
  local name = vim.api.nvim_buf_get_name(buf)
  if name == "" or git_message(name) then
    return false
  end
  return true
end

local function warn_conflict(buf)
  if warned[buf] then
    return
  end
  warned[buf] = true
  local name = vim.fn.fnamemodify(vim.api.nvim_buf_get_name(buf), ":t")
  vim.schedule(function()
    if stopped or not warned[buf] then
      return
    end
    local msg = ("%s changed on disk. :w! keeps your edits, :e! loads the disk version"):format(name)
    local width = vim.o.columns
    if width > 8 and #msg >= width then
      msg = msg:sub(1, width - 1)
    end
    vim.notify(msg, vim.log.levels.WARN)
  end)
end

local function warn_error(buf, err)
  if write_error[buf] then
    return
  end
  write_error[buf] = true
  local text = tostring(err):gsub("%s+", " ")
  local short = text:match("E%d+:[^:]+$") or text:match("E%d+:.*") or text
  short = short:gsub("^%s+", ""):sub(1, 180)
  vim.schedule(function()
    if not stopped then
      vim.notify("Autosave failed: " .. short, vim.log.levels.ERROR)
    end
  end)
end

local function remember_views()
  for _, win in ipairs(vim.api.nvim_list_wins()) do
    if vim.api.nvim_win_is_valid(win) and vim.api.nvim_win_get_config(win).relative == "" then
      local buf = vim.api.nvim_win_get_buf(win)
      if vim.bo[buf].buftype == "" and not freeze_view[buf] then
        local views = user_views[buf]
        if not views then
          views = {}
          user_views[buf] = views
        end
        views[win] = vim.api.nvim_win_call(win, vim.fn.winsaveview)
      end
    end
  end
end

local function restore_user(buf)
  local views = user_views[buf]
  if not views then
    return
  end
  for win, view in pairs(views) do
    if vim.api.nvim_win_is_valid(win) and vim.api.nvim_win_get_buf(win) == buf then
      vim.api.nvim_win_call(win, function()
        vim.fn.winrestview(view)
      end)
    end
  end
end

-- Stat immediately before the write. A check on the poll alone loses the race
-- where the file changes after the poll and before this timer fires.
local function save(buf)
  if not can_save(buf) then
    return
  end
  local name = vim.api.nvim_buf_get_name(buf)
  local now = signature(name)
  local known = vim.b[buf].autosave_sig
  if known == nil then
    vim.b[buf].autosave_sig = now or false
    known = vim.b[buf].autosave_sig
  end
  if type(known) == "string" and now ~= known then
    warn_conflict(buf)
    return
  end
  if now == nil then
    return
  end

  saving = true
  local prev = vim.b[buf].format_on_save
  vim.b[buf].format_on_save = false
  vim.v.errmsg = ""
  local ok, err = pcall(function()
    if vim.api.nvim_get_current_buf() == buf then
      vim.cmd("silent! lockmarks update")
    else
      vim.api.nvim_buf_call(buf, function()
        vim.cmd("silent! lockmarks update")
      end)
    end
  end)
  if prev == nil then
    vim.b[buf].format_on_save = nil
  else
    vim.b[buf].format_on_save = prev
  end
  saving = false

  if not vim.api.nvim_buf_is_valid(buf) then
    return
  end
  if not ok or (vim.bo[buf].modified and vim.v.errmsg ~= "") then
    warn_error(buf, (not ok and err) or vim.v.errmsg)
    return
  end
  local mode = vim.api.nvim_get_mode().mode
  if vim.api.nvim_get_current_buf() == buf and mode:find("^[iR]") then
    -- :update closes the insert undo block. Join the next typed character back.
    join_insert[buf] = true
  end
end

local function arm(buf)
  if stopped or vim.g.autosave == false then
    return
  end
  local timer = timers[buf]
  if not timer then
    timer = vim.uv.new_timer()
    timers[buf] = timer
  end
  timer:start(DEBOUNCE_MS, 0, vim.schedule_wrap(function()
    if not stopped and vim.api.nvim_buf_is_valid(buf) then
      save(buf)
    end
  end))
end

local function disarm(buf)
  local timer = timers[buf]
  if timer then
    timer:stop()
  end
end

local function flush(buf)
  disarm(buf)
  save(buf)
end

function M.setup()
  if vim.g.autosave == nil then
    vim.g.autosave = true
  end
  vim.o.autoread = true

  -- The reload has already moved the cursor by BufReadPre. Hold the saved view
  -- until FileChangedShellPost, which runs after Neovim restores its own.
  vim.api.nvim_create_autocmd("BufReadPre", {
    group = group,
    callback = function(ev)
      local buf = ev.buf
      local name = vim.api.nvim_buf_get_name(buf)
      if name == "" or name ~= vim.b[buf].autosave_name or vim.bo[buf].modified or vim.bo[buf].buftype ~= "" then
        return
      end
      local known = vim.b[buf].autosave_sig
      if type(known) == "string" and signature(name) ~= known then
        freeze_view[buf] = true
      end
    end,
  })

  vim.api.nvim_create_autocmd("BufReadPost", {
    group = group,
    callback = function(ev)
      local buf = ev.buf
      remember(buf)
      warned[buf] = nil
      vim.schedule(function()
        if pending_restore[buf] then
          restore_user(buf)
          pending_restore[buf] = nil
        end
        freeze_view[buf] = nil
      end)
    end,
  })

  vim.api.nvim_create_autocmd({ "BufWritePost", "BufFilePost" }, {
    group = group,
    callback = function(ev)
      -- ":w other.txt" says nothing about this buffer's own file.
      if ev.event == "BufWritePost" and ev.match ~= vim.api.nvim_buf_get_name(ev.buf) then
        return
      end
      remember(ev.buf)
      warned[ev.buf] = nil
      write_error[ev.buf] = nil
    end,
  })

  vim.api.nvim_create_autocmd("BufNewFile", {
    group = group,
    callback = function(ev)
      vim.b[ev.buf].autosave_name = vim.api.nvim_buf_get_name(ev.buf)
      vim.b[ev.buf].autosave_sig = false
    end,
  })

  -- Empty choice: no dialog, and the read-time stamp stays so a manual :w still asks.
  vim.api.nvim_create_autocmd("FileChangedShell", {
    group = group,
    callback = function(ev)
      local buf = ev.buf
      local reason = vim.v.fcs_reason
      if vim.bo[buf].modified and (reason == "conflict" or reason == "deleted" or reason == "changed") then
        warn_conflict(buf)
        vim.v.fcs_choice = ""
        return
      end
      if reason == "deleted" then
        vim.v.fcs_choice = ""
        return
      end
      if reason == "changed" or reason == "mode" or reason == "time" then
        vim.v.fcs_choice = "reload"
      end
    end,
  })

  vim.api.nvim_create_autocmd("FileChangedShellPost", {
    group = group,
    callback = function(ev)
      if freeze_view[ev.buf] then
        pending_restore[ev.buf] = true
        restore_user(ev.buf)
      end
    end,
  })

  vim.api.nvim_create_autocmd({ "CursorMoved", "CursorMovedI", "WinScrolled", "SafeState" }, {
    group = group,
    callback = remember_views,
  })

  vim.api.nvim_create_autocmd({ "TextChanged", "TextChangedI", "TextChangedP" }, {
    group = group,
    callback = function(ev)
      write_error[ev.buf] = nil
      if vim.bo[ev.buf].buftype == "" and vim.bo[ev.buf].modified then
        arm(ev.buf)
      end
    end,
  })

  vim.api.nvim_create_autocmd("InsertCharPre", {
    group = group,
    callback = function(ev)
      if join_insert[ev.buf] then
        join_insert[ev.buf] = nil
        pcall(vim.cmd, "undojoin")
      end
    end,
  })

  vim.api.nvim_create_autocmd("InsertLeave", {
    group = group,
    callback = function(ev)
      join_insert[ev.buf] = nil
    end,
  })

  vim.api.nvim_create_autocmd({ "BufLeave", "WinLeave" }, {
    group = group,
    callback = function(ev)
      -- Scheduled: :q! and "Don't save" leave the buffer too, and have thrown
      -- its edits away by the time this runs.
      vim.schedule(function()
        if not stopped then
          flush(ev.buf)
        end
      end)
    end,
  })

  vim.api.nvim_create_autocmd("FocusLost", {
    group = group,
    callback = function()
      for _, buf in ipairs(vim.api.nvim_list_bufs()) do
        flush(buf)
      end
    end,
  })

  vim.api.nvim_create_autocmd("BufWipeout", {
    group = group,
    callback = function(ev)
      disarm(ev.buf)
      local timer = timers[ev.buf]
      if timer and not timer:is_closing() then
        timer:close()
      end
      timers[ev.buf] = nil
      warned[ev.buf] = nil
      write_error[ev.buf] = nil
      join_insert[ev.buf] = nil
      user_views[ev.buf] = nil
      freeze_view[ev.buf] = nil
      pending_restore[ev.buf] = nil
    end,
  })

  local reload_timer = assert(vim.uv.new_timer())
  reload_timer:start(RELOAD_MS, RELOAD_MS, vim.schedule_wrap(function()
    if stopped or vim.v.exiting ~= vim.NIL then
      return
    end
    pcall(vim.cmd, "silent checktime")
  end))

  vim.api.nvim_create_autocmd("VimLeavePre", {
    group = group,
    callback = function()
      stopped = true
      reload_timer:stop()
      if not reload_timer:is_closing() then
        reload_timer:close()
      end
      for buf, timer in pairs(timers) do
        timer:stop()
        if not timer:is_closing() then
          timer:close()
        end
        timers[buf] = nil
      end
      -- No save here: :qa! means discard, and a plain :qa has already asked.
    end,
  })
end

return M
