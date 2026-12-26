#!/usr/bin/env bash
# Real nvim TUI in a pty. Two profiles: Terminal.app (no kitty protocol) and Ghostty.
# Prints PASS/FAIL per check. Exit 0 only when every check passes.
# Uses a temp XDG_STATE_HOME so the owner's sessions are not touched.
set -u
exec python3 - "$@" << 'PY'
import atexit
import fcntl
import os
import re
import select
import shutil
import signal
import struct
import subprocess
import sys
import tempfile
import termios
import time

FAILS = 0
ROOT = tempfile.mkdtemp(prefix="nvim-term-compat-", dir="/tmp")
STATE = os.path.join(ROOT, "state")
PROJ = os.path.join(ROOT, "proj")
EMPTY = os.path.join(ROOT, "empty")
DRIVE = os.path.join(ROOT, "drive.lua")
os.makedirs(STATE)
os.makedirs(PROJ)
os.makedirs(EMPTY)
atexit.register(lambda: shutil.rmtree(ROOT, ignore_errors=True))
open(os.path.join(PROJ, "main.py"), "w").write('print("hi")\nalpha\nbeta\n')

def result(ok, name, detail=""):
    global FAILS
    line = ("PASS: " if ok else "FAIL: ") + name
    if detail:
        line += " (" + detail.replace("\n", " ")[:300] + ")"
    print(line, flush=True)
    if not ok:
        FAILS += 1

open(DRIVE, "w").write(r'''
local M = {}

local function row_text(row)
  local parts = {}
  for col = 1, vim.o.columns do
    parts[#parts + 1] = vim.fn.screenstring(row, col)
  end
  return table.concat(parts)
end

local function pua_list(text)
  local found = {}
  for _, cp in ipairs(vim.fn.str2list(text)) do
    if (cp >= 0xE000 and cp <= 0xF8FF) or cp >= 0xF0000 then
      found[#found + 1] = string.format("U+%X", cp)
    end
  end
  return found
end

local function file_win()
  for _, win in ipairs(vim.api.nvim_list_wins()) do
    local buf = vim.api.nvim_win_get_buf(win)
    if vim.bo[buf].filetype == "python" then
      return win, buf
    end
  end
end

function M.focus_file()
  local win = file_win()
  if win then
    vim.api.nvim_set_current_win(win)
  end
  return win and "yes" or "no"
end

function M.ready()
  vim.cmd("redraw")
  -- Row 1 is the buffer list only after bufferline has installed its tabline.
  if not (vim.o.tabline or ""):find("bufferline", 1, true) then return "no" end
  if not (vim.o.statusline or ""):find("lualine", 1, true) then return "no" end
  local tree, py = false, false
  for _, buf in ipairs(vim.api.nvim_list_bufs()) do
    if vim.api.nvim_buf_is_loaded(buf) then
      if vim.bo[buf].filetype == "NvimTree" then tree = true end
      if vim.bo[buf].filetype == "python" then py = true end
    end
  end
  local run, mode = false, false
  for row = 1, vim.o.lines do
    local text = row_text(row)
    if text:find("Run", 1, true) then run = true end
    if text:find("NORMAL", 1, true) then mode = true end
  end
  local top = row_text(1)
  if tree and py and run and mode and top:find("main.py", 1, true) then
    return "yes"
  end
  return "no"
end

function M.nerd()
  return vim.g.have_nerd_font and "yes" or "no"
end

-- Text actually drawn in the tabline, statusline, winbar, and explorer.
function M.drawn()
  vim.cmd("redraw")
  local chunks = { "tab:" .. row_text(1) }
  local status_row = vim.o.lines - vim.o.cmdheight
  chunks[#chunks + 1] = "status:" .. row_text(status_row)
  for row = 1, vim.o.lines do
    local text = row_text(row)
    if text:find("Run", 1, true) or text:find("NORMAL", 1, true) then
      chunks[#chunks + 1] = "bar:" .. text
    end
  end
  for _, win in ipairs(vim.api.nvim_list_wins()) do
    local buf = vim.api.nvim_win_get_buf(win)
    if vim.bo[buf].filetype == "NvimTree" then
      local info = vim.fn.getwininfo(win)[1]
      for row = info.winrow, info.winrow + info.height - 1 do
        chunks[#chunks + 1] = "tree:" .. row_text(row)
      end
      for _, line in ipairs(vim.api.nvim_buf_get_lines(buf, 0, -1, false)) do
        chunks[#chunks + 1] = "treeline:" .. line
      end
    end
  end
  return table.concat(chunks, "\n")
end

local function row_cps(row)
  -- screenchars() returns code points. The right half of a double-width
  -- cell is an empty list, so we never splice a UTF-8 character in half.
  local cps = {}
  for col = 1, vim.o.columns do
    local chars = vim.fn.screenchars(row, col)
    if type(chars) == "table" then
      for _, cp in ipairs(chars) do
        if cp > 0 then
          cps[#cps + 1] = cp
        end
      end
    end
  end
  return cps
end

local function collect_pua(found, cps)
  for _, cp in ipairs(cps) do
    if (cp >= 0xE000 and cp <= 0xF8FF) or cp >= 0xF0000 then
      found[string.format("U+%X", cp)] = true
    end
  end
end

function M.pua_clean()
  vim.cmd("redraw")
  local found = {}
  collect_pua(found, row_cps(1))
  collect_pua(found, row_cps(vim.o.lines - vim.o.cmdheight))
  for row = 1, vim.o.lines do
    local cps = row_cps(row)
    local ascii = {}
    for _, cp in ipairs(cps) do
      if cp < 128 then
        ascii[#ascii + 1] = string.char(cp)
      end
    end
    local text = table.concat(ascii)
    if text:find("Run", 1, true) or text:find("NORMAL", 1, true) then
      collect_pua(found, cps)
    end
  end
  for _, win in ipairs(vim.api.nvim_list_wins()) do
    local buf = vim.api.nvim_win_get_buf(win)
    if vim.bo[buf].filetype == "NvimTree" then
      local info = vim.fn.getwininfo(win)[1]
      for row = info.winrow, info.winrow + info.height - 1 do
        collect_pua(found, row_cps(row))
      end
      for _, line in ipairs(vim.api.nvim_buf_get_lines(buf, 0, -1, false)) do
        collect_pua(found, vim.fn.str2list(line))
      end
    end
  end
  local list = {}
  for name in pairs(found) do
    list[#list + 1] = name
  end
  table.sort(list)
  if #list == 0 then
    return "yes"
  end
  return table.concat(list, ",")
end

function M.pua_present()
  local text = ""
  for _, buf in ipairs(vim.api.nvim_list_bufs()) do
    if vim.bo[buf].filetype == "NvimTree" then
      text = table.concat(vim.api.nvim_buf_get_lines(buf, 0, -1, false), "\n")
    end
  end
  if #pua_list(text) > 0 then return "yes" end
  return "no"
end

local function set_lines(lines)
  local win, buf = file_win()
  if not win then return "no" end
  vim.api.nvim_set_current_win(win)
  vim.api.nvim_buf_set_lines(buf, 0, -1, false, lines)
  vim.api.nvim_win_set_cursor(win, { 1, 0 })
  return "yes"
end

function M.prep_move()
  return set_lines({ "alpha", "beta" })
end

function M.moved()
  local _, buf = file_win()
  if not buf then return "no" end
  local lines = vim.api.nvim_buf_get_lines(buf, 0, 2, false)
  if lines[1] == "beta" and lines[2] == "alpha" then return "yes" end
  return table.concat(lines, "|")
end

function M.prep_comment()
  return set_lines({ 'print("hi")' })
end

function M.commented()
  local _, buf = file_win()
  if not buf then return "no" end
  local line = vim.api.nvim_buf_get_lines(buf, 0, 1, false)[1] or ""
  if line:find("^%s*#") then return "yes" end
  return line
end

function M.prep_save()
  return set_lines({ 'print("saved-token")' })
end

function M.saved()
  local _, buf = file_win()
  if not buf then return "no" end
  if vim.bo[buf].modified then return "still-modified" end
  local path = vim.api.nvim_buf_get_name(buf)
  local text = table.concat(vim.fn.readfile(path), "\n")
  if text:find("saved-token", 1, true) then return "yes" end
  return text
end

function M.prep_f13()
  package.loaded["dap"] = nil
  return set_lines({ "keep" })
end

function M.f13()
  local _, buf = file_win()
  local line = buf and vim.api.nvim_buf_get_lines(buf, 0, 1, false)[1] or ""
  if package.loaded["dap"] and line == "keep" then return "yes" end
  return "dap=" .. tostring(package.loaded["dap"] ~= nil) .. " line=" .. line
end

local function has_ft(ft)
  for _, buf in ipairs(vim.api.nvim_list_bufs()) do
    if vim.api.nvim_buf_is_loaded(buf) and vim.bo[buf].filetype == ft then
      return true
    end
  end
  return false
end

local function has_terminal()
  for _, buf in ipairs(vim.api.nvim_list_bufs()) do
    if vim.api.nvim_buf_is_loaded(buf) and vim.bo[buf].buftype == "terminal" then
      return true
    end
  end
  return false
end

function M.tree()
  return has_ft("NvimTree") and "yes" or "no"
end

function M.telescope()
  return has_ft("TelescopePrompt") and "yes" or "no"
end

function M.terminal()
  -- A closed toggleterm keeps its buffer. Only a visible window counts.
  for _, win in ipairs(vim.api.nvim_list_wins()) do
    local buf = vim.api.nvim_win_get_buf(win)
    if vim.bo[buf].buftype == "terminal" and vim.api.nvim_win_get_config(win).relative == "" then
      return "yes"
    end
  end
  return "no"
end

function M.trouble()
  if has_ft("trouble") or has_ft("Trouble") then return "yes" end
  return "no"
end

local function leader_items()
  local items = {}
  local function consider(mode, maps)
    for _, map in ipairs(maps) do
      local lhs = map.lhs or ""
      if lhs:sub(1, 1) == " " or lhs:sub(1, 7) == "<Space>" or lhs:sub(1, 8) == "<leader>" then
        items[#items + 1] = { mode = mode, lhs = lhs, desc = map.desc or "" }
      end
    end
  end
  for _, mode in ipairs({ "n", "x", "i", "t" }) do
    consider(mode, vim.api.nvim_get_keymap(mode))
    consider(mode, vim.api.nvim_buf_get_keymap(0, mode))
  end
  return items
end

local function show_lhs(lhs)
  if lhs:sub(1, 1) == " " then
    return "<Space>" .. lhs:sub(2)
  end
  return lhs
end

function M.leader_conflicts()
  local items = leader_items()
  local bad = {}
  for _, longer in ipairs(items) do
    for _, shorter in ipairs(items) do
      local bare_leader = shorter.lhs == " " or shorter.lhs == "<Space>" or shorter.lhs == "<leader>"
      if not bare_leader and longer.mode == shorter.mode and #shorter.lhs < #longer.lhs and longer.lhs:sub(1, #shorter.lhs) == shorter.lhs then
        bad[#bad + 1] = longer.mode .. " " .. show_lhs(shorter.lhs) .. " prefixes " .. show_lhs(longer.lhs)
      end
    end
  end
  if #bad == 0 then
    return "yes"
  end
  return table.concat(bad, "; ")
end

function M.leader_list()
  local items = leader_items()
  table.sort(items, function(a, b)
    if a.lhs ~= b.lhs then
      return a.lhs < b.lhs
    end
    return a.mode < b.mode
  end)
  local lines = {}
  local seen = {}
  for _, item in ipairs(items) do
    local line = item.mode .. " " .. show_lhs(item.lhs) .. " " .. item.desc
    if not seen[line] then
      seen[line] = true
      lines[#lines + 1] = line
    end
  end
  return table.concat(lines, "\n")
end

return M
''')

def headless(name, term, program):
    env = os.environ.copy()
    env["XDG_STATE_HOME"] = STATE
    env["TERM"] = term
    env["TERM_PROGRAM"] = program
    env.pop("NVIM_NERD_FONT", None)
    env.pop("TMUX", None)
    env.pop("COLORTERM", None)
    try:
        proc = subprocess.run(
            ["nvim", "--headless", "+qa"],
            cwd=EMPTY, env=env, capture_output=True, text=True, timeout=90,
        )
    except subprocess.TimeoutExpired:
        result(False, name, "timed out")
        return
    text = proc.stdout + "\n" + proc.stderr
    bad = re.search(r"Error detected|stack traceback|^E[0-9]+:", text, re.M)
    result(proc.returncode == 0 and not bad, name, "" if not bad else bad.group(0))

print("== headless startup ==")
headless("headless terminal-app", "xterm-256color", "Apple_Terminal")
headless("headless ghostty", "xterm-ghostty", "ghostty")

def _open_pty():
    """Master fd and slave path. os.forkpty is unreliable on this Python."""
    import ctypes
    libc = ctypes.CDLL("/usr/lib/libSystem.B.dylib")
    libc.grantpt.argtypes = [ctypes.c_int]
    libc.unlockpt.argtypes = [ctypes.c_int]
    libc.ptsname.argtypes = [ctypes.c_int]
    libc.ptsname.restype = ctypes.c_char_p
    master = os.open("/dev/ptmx", os.O_RDWR | os.O_NOCTTY)
    if libc.grantpt(master) != 0 or libc.unlockpt(master) != 0:
        raise OSError("grantpt/unlockpt failed")
    name = libc.ptsname(master)
    if not name:
        raise OSError("ptsname failed")
    return master, name.decode()


class Nvim:
    def __init__(self, profile, term, program):
        self.profile = profile
        self.sock = os.path.join(ROOT, profile + ".sock")
        self.output = b""
        self.dead = False
        master, slave_name = _open_pty()
        pid = os.fork()
        if pid == 0:
            try:
                os.close(master)
                os.setsid()
                slave = os.open(slave_name, os.O_RDWR)
                os.dup2(slave, 0)
                os.dup2(slave, 1)
                os.dup2(slave, 2)
                if slave > 2:
                    os.close(slave)
                os.chdir(PROJ)
                os.environ["XDG_STATE_HOME"] = STATE
                os.environ["TERM"] = term
                os.environ["TERM_PROGRAM"] = program
                os.environ.pop("NVIM_NERD_FONT", None)
                os.environ.pop("TMUX", None)
                os.environ.pop("COLORTERM", None)
                try:
                    fcntl.ioctl(0, termios.TIOCSWINSZ, struct.pack("HHHH", 40, 100, 0, 0))
                except OSError:
                    pass
                os.execvp("nvim", ["nvim", "--listen", self.sock, "-i", "NONE", "main.py"])
            except Exception as err:
                try:
                    open(os.path.join(ROOT, "spawn-error.txt"), "w").write(repr(err))
                except Exception:
                    pass
                os._exit(127)
        self.pid = pid
        self.fd = master
        try:
            fcntl.ioctl(self.fd, termios.TIOCSWINSZ, struct.pack("HHHH", 40, 100, 0, 0))
        except OSError:
            pass

    def drain(self, seconds):
        end = time.time() + seconds
        while time.time() < end:
            ready, _, _ = select.select([self.fd], [], [], min(0.1, end - time.time()))
            if not ready:
                continue
            try:
                chunk = os.read(self.fd, 65536)
            except OSError:
                break
            if not chunk:
                break
            self.output = (self.output + chunk)[-8000:]

    def rpc(self, fn, timeout=20):
        if self.dead:
            return "nvim exited"
        expr = "luaeval('dofile(\"%s\").%s()')" % (DRIVE, fn)
        proc = subprocess.run(
            ["nvim", "--server", self.sock, "--remote-expr", expr],
            capture_output=True, text=True, timeout=timeout,
        )
        if proc.returncode != 0:
            err = (proc.stderr or proc.stdout or "rpc failed").strip()
            lines = [ln.strip() for ln in err.splitlines() if ln.strip()]
            brief = lines[0][:240] if lines else "rpc failed"
            raise RuntimeError(brief)
        return proc.stdout.strip().strip('"')

    def alive(self):
        try:
            pid, _status = os.waitpid(self.pid, os.WNOHANG)
        except ChildProcessError:
            return False
        return pid == 0

    def wait_rpc(self, fn, want, seconds):
        last = "no-rpc"
        end = time.time() + seconds
        while time.time() < end:
            if not self.alive():
                note = ""
                err_path = os.path.join(ROOT, "spawn-error.txt")
                if os.path.exists(err_path):
                    note = open(err_path).read()
                return "nvim exited " + note
            self.drain(0.2)
            try:
                last = self.rpc(fn)
            except Exception as err:
                last = str(err)
                continue
            if last == want:
                return last
        return last

    def send(self, data):
        if self.dead:
            return
        try:
            os.write(self.fd, data)
        except OSError:
            self.dead = True
            return
        self.drain(0.15)

    def close(self):
        try:
            subprocess.run(
                ["nvim", "--server", self.sock, "--remote-expr", 'execute("qa!")'],
                capture_output=True, text=True, timeout=5,
            )
        except Exception:
            pass
        self.drain(0.3)
        try:
            os.killpg(self.pid, signal.SIGTERM)
        except (ProcessLookupError, PermissionError, OSError):
            pass
        try:
            os.close(self.fd)
        except OSError:
            pass
        try:
            os.waitpid(self.pid, 0)
        except ChildProcessError:
            pass

def check(nvim, name, fn, want, seconds):
    if nvim.dead:
        return
    got = nvim.wait_rpc(fn, want, seconds)
    if got.startswith("nvim exited"):
        nvim.dead = True
    result(got == want, nvim.profile + " " + name, "" if got == want else got)

def run_profile(profile, term, program, expect_nerd):
    print("== %s ==" % profile)
    try:
        nvim = Nvim(profile, term, program)
    except Exception as err:
        result(False, profile + " pty", str(err))
        return
    try:
        check(nvim, "ui is up", "ready", "yes", 45)
        check(nvim, "have_nerd_font", "nerd", "yes" if expect_nerd else "no", 5)
        if profile == "terminal-app":
            print(nvim.rpc("leader_list"))
        check(nvim, "no leader prefix conflicts", "leader_conflicts", "yes", 5)
        if expect_nerd:
            check(nvim, "explorer icons use a nerd glyph", "pua_present", "yes", 5)
        else:
            check(nvim, "no private-use glyphs in the chrome", "pua_clean", "yes", 5)
        nvim.rpc("prep_f13")
        nvim.send(b"\x1b[25~")  # Terminal.app Shift-F5
        check(nvim, "shift-f5 bytes stop debugging", "f13", "yes", 20)
        nvim.rpc("prep_move")
        nvim.send(b" mj")
        check(nvim, "space m j moves the line", "moved", "yes", 5)
        nvim.rpc("prep_comment")
        nvim.send(bytes([0x1F]))  # Ctrl-/
        check(nvim, "ctrl-/ bytes toggle comment", "commented", "yes", 5)
        nvim.rpc("prep_save")
        nvim.send(bytes([0x13]))  # Ctrl-S
        check(nvim, "ctrl-s saves", "saved", "yes", 5)
        nvim.rpc("focus_file")
        nvim.send(bytes([0x02]))  # Ctrl-B, tree starts open
        check(nvim, "ctrl-b closes explorer", "tree", "no", 5)
        nvim.send(b" e")
        check(nvim, "space e opens explorer", "tree", "yes", 5)
        nvim.rpc("focus_file")
        nvim.send(bytes([0x10]))  # Ctrl-P
        check(nvim, "ctrl-p opens find files", "telescope", "yes", 15)
        nvim.send(b"\x1b")
        check(nvim, "escape closes find files", "telescope", "no", 5)
        nvim.send(b" p")
        check(nvim, "space p opens command palette", "telescope", "yes", 10)
        nvim.send(b"\x1b")
        check(nvim, "escape closes command palette", "telescope", "no", 5)
        nvim.send(bytes([0x1C]))  # Ctrl-\
        check(nvim, "ctrl-backslash opens terminal", "terminal", "yes", 15)
        nvim.send(bytes([0x1C]))
        check(nvim, "ctrl-backslash closes terminal", "terminal", "no", 5)
        nvim.rpc("focus_file")
        nvim.send(b" t")
        check(nvim, "space t opens terminal", "terminal", "yes", 8)
        nvim.send(bytes([0x1C]))
        check(nvim, "terminal closed again", "terminal", "no", 5)
        nvim.rpc("focus_file")
        nvim.send(b" q")
        check(nvim, "space q opens problems", "trouble", "yes", 15)
    except Exception as err:
        result(False, profile + " crashed", str(err))
    finally:
        nvim.close()

run_profile("terminal-app", "xterm-256color", "Apple_Terminal", False)
run_profile("ghostty", "xterm-ghostty", "ghostty", True)

print()
if FAILS == 0:
    print("All checks passed.")
    sys.exit(0)
print("%d check(s) failed." % FAILS)
sys.exit(1)
PY
