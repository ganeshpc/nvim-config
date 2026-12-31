-- Run the open file without debugging (VS Code's ▶ Run and Ctrl-F5).
-- Keys: lua/config/keymaps.lua. Output: one toggleterm split at the bottom.

local M = {}

-- Not the Ctrl-` shell. That one is toggleterm's first terminal; this id stays 9.
local RUN_ID = 9

local BINS = {
  javascript = "node",
  typescript = "node", -- Node 24 runs .ts files directly.
  java = "java",
  sh = "sh",
  bash = "bash",
  zsh = "zsh",
}

local function usable(path)
  if path and path ~= "" and vim.fn.executable(path) == 1 then
    return path
  end
end

-- Project venv first, then a venv that is already active, then python3.
local function python_bin(root)
  local from_root = usable(root .. "/.venv/bin/python") or usable(root .. "/venv/bin/python")
  if from_root then
    return from_root
  end
  local env = vim.env.VIRTUAL_ENV
  if env and env ~= "" then
    local from_env = usable(env .. "/bin/python")
    if from_env then
      return from_env
    end
  end
  return "python3"
end

local function runnable(ft)
  return ft == "python" or BINS[ft] ~= nil
end

-- Git root so imports resolve. A file outside a repo runs from its own directory.
local function project_root(path)
  local dir = vim.fn.fnamemodify(path, ":p:h")
  return vim.fs.root(dir, ".git") or dir
end

-- Shell command for this buffer, or nil when it cannot be run.
-- Neovim files most bash scripts as "sh" and sets b:is_bash.
local function build_command(buf, path, root)
  local ft = vim.bo[buf].filetype
  local is_bash = vim.b[buf].is_bash
  local bin
  if ft == "python" then
    bin = python_bin(root)
  elseif ft == "bash" or (ft == "sh" and (is_bash == 1 or is_bash == true)) then
    bin = "bash"
  else
    bin = BINS[ft]
  end
  if not bin then
    return nil
  end
  return vim.fn.shellescape(bin) .. " " .. vim.fn.shellescape(path)
end

-- Keep a shell after the program exits so the output stays on screen and
-- Ctrl-` can close the split. Skip rc files; they sometimes clear the screen.
local function linger_shell()
  local shell = vim.o.shell
  local name = vim.fn.fnamemodify(shell, ":t")
  if name == "zsh" then
    return "exec " .. vim.fn.shellescape(shell) .. " -f"
  end
  if name == "bash" then
    return "exec " .. vim.fn.shellescape(shell) .. " --norc"
  end
  return "exec " .. vim.fn.shellescape(shell)
end

-- Real file windows only. nvim-tree, terminals, Claude, Trouble, help,
-- dap-ui, Telescope, and floats are not normal file buffers, so they stay quiet.
local function should_show(win, buf)
  if not vim.api.nvim_win_is_valid(win) or not vim.api.nvim_buf_is_valid(buf) then
    return false
  end
  if vim.api.nvim_win_get_config(win).relative ~= "" then
    return false
  end
  local bo = vim.bo[buf]
  if bo.buftype ~= "" or vim.api.nvim_buf_get_name(buf) == "" then
    return false
  end
  return runnable(bo.filetype)
end

-- Right-aligned. The window id is the click region's minwid, so the click
-- runs that window's file even when focus has not moved yet.
local function winbar_text(win)
  return string.format("%%=%%%d@v:lua.require'config.runner'.click@ ▶ Run %%X", win)
end

local function apply(win)
  if not vim.api.nvim_win_is_valid(win) then
    return
  end
  local buf = vim.api.nvim_win_get_buf(win)
  local value = should_show(win, buf) and winbar_text(win) or ""
  -- Assigning the same winbar again makes the window redraw and jump.
  if vim.wo[win].winbar ~= value then
    vim.wo[win].winbar = value
  end
end

local function apply_all()
  for _, win in ipairs(vim.api.nvim_list_wins()) do
    apply(win)
  end
end

function M.click(winid, _, button)
  if button and button ~= "l" then
    return
  end
  winid = tonumber(winid)
  if not winid or not vim.api.nvim_win_is_valid(winid) then
    M.run()
    return
  end
  vim.api.nvim_set_current_win(winid)
  M.run(vim.api.nvim_win_get_buf(winid))
end

local function launch(cmd, dir)
  require("lazy").load({ plugins = { "toggleterm.nvim" } })
  local terms = require("toggleterm.terminal")
  local existing = terms.get(RUN_ID, true)
  if existing then
    -- Same terminal id, new process: the previous program stops and the
    -- screen shows only this run.
    existing:shutdown()
  end
  local term = terms.Terminal:new({
    id = RUN_ID,
    dir = dir,
    direction = "horizontal",
    hidden = false,
    display_name = "Run",
    cmd = cmd .. "; " .. linger_shell(),
  })
  local opened, err = pcall(function()
    term:open()
  end)
  if not opened then
    pcall(function()
      term:shutdown()
    end)
    local detail = tostring(err):match("^[^\n]*") or "unknown error"
    vim.notify("Couldn't open the run terminal: " .. detail, vim.log.levels.ERROR)
    return
  end
  -- A new split copies the editor's winbar. Clear special windows after
  -- toggleterm's own open hooks, still before the next redraw.
  vim.schedule(apply_all)
end

-- Save every changed file, since the program may import any of them. Returns the
-- names that could not be saved. Untitled buffers have no path, so they are skipped.
local function save_all()
  local failed = {}
  for _, buf in ipairs(vim.api.nvim_list_bufs()) do
    local name = vim.api.nvim_buf_get_name(buf)
    if vim.bo[buf].modified and vim.bo[buf].buftype == "" and name ~= "" then
      local ok = pcall(vim.api.nvim_buf_call, buf, function()
        vim.cmd.write()
      end)
      -- Still modified when an "overwrite anyway?" question got a no.
      if not ok or vim.bo[buf].modified then
        failed[#failed + 1] = vim.fn.fnamemodify(name, ":t")
      end
    end
  end
  return failed
end

function M.run(buf)
  buf = buf or vim.api.nvim_get_current_buf()
  if not vim.api.nvim_buf_is_valid(buf) then
    vim.notify("No file to run", vim.log.levels.WARN)
    return
  end
  local name = vim.api.nvim_buf_get_name(buf)
  if name == "" then
    vim.notify("Save the file before running it", vim.log.levels.WARN)
    return
  end
  local path = vim.fn.fnamemodify(name, ":p")
  local root = project_root(path)
  local ft = vim.bo[buf].filetype
  local cmd = build_command(buf, path, root)
  if not cmd then
    vim.notify(ft ~= "" and ("Can't run a " .. ft .. " file") or "Can't run this file", vim.log.levels.WARN)
    return
  end
  local failed = save_all()
  if #failed > 0 then
    vim.notify("Not running, couldn't save: " .. table.concat(failed, ", "), vim.log.levels.ERROR)
    return
  end
  launch(cmd, root)
end

function M.setup()
  local group = vim.api.nvim_create_augroup("runner_winbar", { clear = true })
  -- Window-local, and only rewritten when the text changes, so other
  -- windows don't gain a bar and the editor doesn't flicker on focus.
  vim.api.nvim_create_autocmd({ "BufWinEnter", "WinEnter", "FileType", "TermOpen" }, {
    group = group,
    callback = function()
      apply(vim.api.nvim_get_current_win())
    end,
  })
  -- nvim-tree opens inside VimEnter. Autocmds do not nest, so that split
  -- would keep a winbar copied from the editor. Correct every window once
  -- startup has finished, before the first redraw.
  vim.api.nvim_create_autocmd("VimEnter", {
    group = group,
    callback = function()
      vim.schedule(apply_all)
    end,
  })
end

return M
