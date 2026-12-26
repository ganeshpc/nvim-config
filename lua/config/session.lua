-- Reopen the files, splits, tabs, and cursor from the last time Neovim
-- quit in this folder (like VS Code). One session file per folder, under
-- stdpath("state") .. "/sessions/".
--
-- This runs only for `nvim` with no arguments, or `nvim` with one directory.
-- A file on the command line, a diff, a git commit, or stdin does not
-- restore a session and does not overwrite the saved one.
--
-- lua/plugins/explorer.lua calls restore() after :cd and before the file
-- tree opens. That call is scheduled so it is not inside VimEnter:
-- sourcing a session from a non-nested autocmd skips filetype detection,
-- and then treesitter, LSP, and the buffer tabs never start.

local M = {}

-- Hidden listed files stay (buffer tabs). Tab pages stay.
-- Terminals, blank windows, help, options, and globals stay out, so a
-- session cannot clobber settings or reopen a tool window.
vim.opt.sessionoptions = { "buffers", "curdir", "folds", "tabpages", "winsize" }

-- Set by :SessionForget. This exit must not write the file back.
local skip_save = false

-- Decided once, from the startup arguments. A session can change the
-- argument list when it loads; that must not turn saving off.
local decided = false
local is_active = false

local function folder_key()
  local raw = vim.fn.getcwd()
  local real = vim.uv.fs_realpath(raw)
  local cwd = (real and real ~= "") and real or raw
  if cwd ~= "/" and cwd:sub(-1) == "/" then
    cwd = cwd:sub(1, -2)
  end
  return (cwd:gsub("[^%w%-%._]", function(char)
    return string.format("%%%02X", string.byte(char))
  end))
end

function M.path()
  return vim.fn.stdpath("state") .. "/sessions/" .. folder_key() .. ".vim"
end

local function compute_active()
  if vim.g.explorer_started_with_stdin or vim.o.diff then
    return false
  end
  local ft = vim.bo.filetype
  if ft == "gitcommit" or ft == "gitrebase" then
    return false
  end
  local argc = vim.fn.argc()
  if argc == 0 then
    return true
  end
  return argc == 1 and vim.fn.isdirectory(vim.fn.argv(0)) == 1
end

function M.active()
  if not decided then
    is_active = compute_active()
    decided = true
  end
  return is_active
end

-- A buffer the user actually edits. Tool windows (tree, terminal, help,
-- quickfix, DAP, Trouble, Claude) are not these: they have a buftype,
-- no file name, or a plugin filetype.
local function is_plugin_filetype(ft)
  if ft == "" then
    return false
  end
  if ft == "NvimTree" or ft == "Trouble" or ft == "trouble" or ft == "toggleterm"
    or ft == "claudecode" or ft == "help" or ft == "qf" or ft == "checkhealth"
    or ft == "man" or ft == "lazy" or ft == "mason" or ft == "notify"
    or ft == "fugitive" or ft == "fugitiveblame" or ft == "NeogitStatus"
    or ft == "DiffviewFiles" or ft == "DiffviewFileHistory" or ft == "oil"
    or ft == "dap-repl" or ft == "dap-float" then
    return true
  end
  return ft:find("^dapui_", 1, false) ~= nil
    or ft:find("^snacks_", 1, false) ~= nil
    or ft:find("^Telescope", 1, false) ~= nil
end

local function is_real_file(buf)
  if not vim.api.nvim_buf_is_valid(buf) then
    return false
  end
  local bo = vim.bo[buf]
  if not bo.buflisted or bo.buftype ~= "" or is_plugin_filetype(bo.filetype) then
    return false
  end
  local name = vim.api.nvim_buf_get_name(buf)
  if name == "" or vim.fn.isdirectory(name) == 1 then
    return false
  end
  return true
end

local function any_real_file()
  for _, buf in ipairs(vim.api.nvim_list_bufs()) do
    if is_real_file(buf) then
      return true
    end
  end
  return false
end

local function stop_terminal(buf)
  if vim.bo[buf].buftype ~= "terminal" then
    return
  end
  local job = vim.b[buf].terminal_job_id
  if job and job > 0 then
    pcall(vim.fn.jobstop, job)
  end
  pcall(function()
    vim.bo[buf].modified = false
  end)
end

-- Drop tool windows before :mksession. With "buffers" in 'sessionoptions',
-- a listed terminal or tree buffer would come back as a blank window.
local function wipe_non_file_buffers()
  for _, buf in ipairs(vim.api.nvim_list_bufs()) do
    if vim.api.nvim_buf_is_valid(buf) and not is_real_file(buf) then
      local shown = vim.fn.win_findbuf(buf)
      local last_window = #vim.api.nvim_list_wins() <= 1 and #shown > 0
      if not last_window then
        stop_terminal(buf)
        pcall(vim.api.nvim_buf_delete, buf, { force = true })
      end
    end
  end
end

local function close_tabs_without_files()
  for _, tab in ipairs(vim.api.nvim_list_tabpages()) do
    if vim.api.nvim_tabpage_is_valid(tab) and #vim.api.nvim_list_tabpages() > 1 then
      local has_file = false
      for _, win in ipairs(vim.api.nvim_tabpage_list_wins(tab)) do
        local cfg = vim.api.nvim_win_get_config(win)
        if cfg.relative == "" and is_real_file(vim.api.nvim_win_get_buf(win)) then
          has_file = true
          break
        end
      end
      if not has_file then
        pcall(function()
          vim.api.nvim_set_current_tabpage(tab)
          vim.cmd("tabclose")
        end)
      end
    end
  end
end

-- :mksession records whichever window is current. Prefer a real file so
-- quitting from the tree or a terminal does not become the restored view.
local function focus_real_file()
  local cur = vim.api.nvim_get_current_win()
  local cfg = vim.api.nvim_win_get_config(cur)
  if cfg.relative == "" and is_real_file(vim.api.nvim_win_get_buf(cur)) then
    return
  end
  for _, win in ipairs(vim.api.nvim_list_wins()) do
    local wcfg = vim.api.nvim_win_get_config(win)
    if wcfg.relative == "" and is_real_file(vim.api.nvim_win_get_buf(win)) then
      vim.api.nvim_set_current_win(win)
      return
    end
  end
  for _, buf in ipairs(vim.api.nvim_list_bufs()) do
    if is_real_file(buf) then
      pcall(vim.api.nvim_set_current_buf, buf)
      return
    end
  end
end

local function delete_session_file()
  local path = M.path()
  if vim.fn.filereadable(path) == 1 then
    vim.fn.delete(path)
  end
end

function M.restore()
  if not M.active() then
    return
  end
  local path = M.path()
  if vim.fn.filereadable(path) ~= 1 then
    return
  end
  -- silent: a missing file in an old session should not wait for Enter.
  local ok, err = pcall(vim.cmd, "silent source " .. vim.fn.fnameescape(path))
  if not ok then
    local line = tostring(err):match("^[^\n]*") or "unknown error"
    vim.notify("Couldn't restore this folder's session: " .. line, vim.log.levels.WARN)
  end
end

function M.save()
  -- `nvim +qa` exits before VimEnter. The files are not restored yet, so
  -- saving now would overwrite the session with an empty layout.
  if skip_save or vim.v.vim_did_enter == 0 or not M.active() then
    return
  end
  if not any_real_file() then
    delete_session_file()
    return
  end
  -- `nvim <dir>` leaves the directory on the argument list. Don't let the
  -- session open that directory as a buffer next time.
  if vim.fn.argc() == 1 and vim.fn.isdirectory(vim.fn.argv(0)) == 1 then
    pcall(vim.cmd, "silent! %argdelete")
  end
  pcall(function()
    local api = require("nvim-tree.api")
    if api.tree.is_visible() then
      api.tree.close()
    end
  end)
  wipe_non_file_buffers()
  close_tabs_without_files()
  focus_real_file()
  wipe_non_file_buffers()

  local path = M.path()
  local dir = vim.fn.fnamemodify(path, ":h")
  if vim.fn.isdirectory(dir) == 0 and vim.fn.mkdir(dir, "p") ~= 1 then
    vim.notify("Couldn't create the session folder: " .. dir, vim.log.levels.WARN)
    return
  end
  local ok, err = pcall(vim.cmd, "mksession! " .. vim.fn.fnameescape(path))
  if not ok then
    local line = tostring(err):match("^[^\n]*") or "unknown error"
    vim.notify("Couldn't save this folder's session: " .. line, vim.log.levels.WARN)
  end
end

function M.forget()
  skip_save = true
  delete_session_file()
  vim.notify("Forgot the saved layout for this folder")
end

vim.api.nvim_create_autocmd("VimLeavePre", {
  group = vim.api.nvim_create_augroup("folder_session", { clear = true }),
  desc = "Save this folder's window layout",
  callback = function()
    M.save()
  end,
})

vim.api.nvim_create_user_command("SessionForget", function()
  M.forget()
end, { desc = "Forget this folder's saved layout" })

return M
