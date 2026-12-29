#!/usr/bin/env python3
"""Files open in the editor window, never in a side panel.

Drives a real Neovim through a pty. Temp project, temp XDG_STATE_HOME,
and `cat` instead of the claude CLI. Prints PASS/FAIL and exits non-zero
on failure.
"""
import fcntl
import os
import pty
import shutil
import signal
import struct
import subprocess
import sys
import tempfile
import termios
import threading
import time

PANELS = ("claude", "term", "qf", "trouble", "tree", "help")
ACTIONS = ("files", "buffers", "grep", "edit", "buffer", "find", "ctrl-o", "ctrl-6", "tab")

HELPER = r"""
function _G.PanelState()
  local cur = vim.api.nvim_get_current_win()
  local rows = { "mode=" .. vim.api.nvim_get_mode().mode, "line=" .. vim.api.nvim_get_current_line() }
  for _, w in ipairs(vim.api.nvim_tabpage_list_wins(0)) do
    if vim.api.nvim_win_get_config(w).relative == "" then
      local b = vim.api.nvim_win_get_buf(w)
      local title = vim.w[w].quickfix_title or ""
      local job = vim.b[b].terminal_job_id or 0
      rows[#rows + 1] = table.concat({
        w, w == cur and 1 or 0, vim.bo[b].filetype, vim.bo[b].buftype,
        vim.fn.fnamemodify(vim.api.nvim_buf_get_name(b), ":t"),
        vim.api.nvim_win_get_cursor(w)[1],
        vim.api.nvim_win_get_height(w), vim.api.nvim_win_get_width(w),
        vim.wo[w].winfixheight and 1 or 0, vim.wo[w].number and 1 or 0,
        (vim.wo[w].winbar or ""):gsub("[\t\n]", " "),
        tostring(title):gsub("[\t\n]", " "), job, b,
      }, "\t")
    end
  end
  return table.concat(rows, "\n")
end
"""


def parse(raw):
    mode, text, wins = "?", "", []
    for row in (raw or "").splitlines():
        if row.startswith("mode="):
            mode = row[5:]
        elif row.startswith("line="):
            text = row[5:]
        elif row:
            p = row.split("\t")
            if len(p) >= 14:
                wins.append({
                    "win": int(p[0]), "focus": p[1] == "1", "ft": p[2], "bt": p[3],
                    "name": p[4], "line": int(p[5]), "h": int(p[6]), "w": int(p[7]),
                    "wfh": p[8] == "1", "num": p[9] == "1", "winbar": p[10],
                    "title": p[11], "job": int(p[12]), "buf": int(p[13]),
                })
    return mode, text, wins


class Nvim:
    def __init__(self, work, state, sock):
        self.sock = sock
        self.alive = False
        if os.path.exists(sock):
            os.remove(sock)
        self.pid, self.fd = pty.fork()
        if self.pid == 0:
            os.chdir(work)
            os.environ.update(TERM="xterm-256color", XDG_STATE_HOME=state, NVIM_NERD_FONT="0")
            helper = os.path.join(work, "_helper.lua")
            os.execvp("nvim", ["nvim", "-i", "NONE", "--listen", sock, "--cmd", "luafile " + helper,
                               "a.txt", "b.txt", "c.txt", "d.txt"])
        fcntl.ioctl(self.fd, termios.TIOCSWINSZ, struct.pack("HHHH", 40, 160, 0, 0))
        threading.Thread(target=self._drain, daemon=True).start()
        self.alive = True
        self.wait_lua('vim.v.vim_did_enter == 1 and vim.fn.exists(":NvimTreeFocus") == 2', 25)
        self.wait_lua(
            '(function() for _,w in ipairs(vim.api.nvim_list_wins()) do '
            'if vim.bo[vim.api.nvim_win_get_buf(w)].filetype=="NvimTree" then return true end end return false end)()',
            15,
        )
        for name in ("b.txt", "c.txt", "d.txt", "a.txt"):
            self.cmd("edit " + name)

    def _drain(self):
        try:
            while os.read(self.fd, 65536):
                pass
        except OSError:
            pass

    def lua(self, code):
        expr = "luaeval('(function() %s end)()')" % code.replace("'", "''")
        try:
            result = subprocess.run(
                ["nvim", "--server", self.sock, "--remote-expr", expr],
                capture_output=True, text=True, timeout=15,
            )
        except subprocess.TimeoutExpired:
            return "TIMEOUT"
        return (result.stdout + result.stderr).strip()

    def wait_lua(self, code, timeout):
        end = time.time() + timeout
        while time.time() < end:
            if self.lua("return (%s) and 1 or 0" % code) == "1":
                return True
            time.sleep(0.1)
        return False

    def keys(self, data, pause=0.15):
        os.write(self.fd, data if isinstance(data, bytes) else data.encode())
        time.sleep(pause)

    def cmd(self, command):
        got = self.lua("vim.cmd([[%s]]) return 1" % command)
        return got == "1"

    def state(self):
        return parse(self.lua("return PanelState()"))

    def normal(self):
        # <C-\> is ToggleTerm in this config, so it must not be used to leave
        # terminal mode: that closes Claude and opens another terminal.
        self.lua('vim.cmd("stopinsert") return 1')
        time.sleep(0.05)
        self.lua('vim.cmd("stopinsert") return 1')
        self.wait_lua('vim.api.nvim_get_mode().mode == "n" or vim.api.nvim_get_mode().mode == "nt"', 2)

    def kill(self):
        if not self.alive:
            return
        self.alive = False
        try:
            os.killpg(self.pid, signal.SIGKILL)
        except (ProcessLookupError, PermissionError):
            try:
                os.kill(self.pid, signal.SIGKILL)
            except ProcessLookupError:
                pass
        try:
            os.waitpid(self.pid, 0)
        except ChildProcessError:
            pass


def panel_rows(wins, kind):
    def match(w):
        if kind == "claude":
            return w["ft"] == "claudecode"
        if kind == "term":
            return w["ft"] == "toggleterm"
        if kind == "qf":
            return w["ft"] == "qf" or w["bt"] == "quickfix"
        if kind == "trouble":
            return w["ft"] == "trouble"
        if kind == "tree":
            return w["ft"] == "NvimTree"
        if kind == "help":
            return w["ft"] == "help" or w["bt"] == "help"
        if kind == "dapui":
            return w["ft"].startswith("dapui_")
        if kind == "plainterm":
            return w["bt"] == "terminal" and w["ft"] not in ("toggleterm", "claudecode")
        return False
    return [w for w in wins if match(w)]


def focus(n, kind):
    if kind == "claude":
        # ClaudeCodeFocus hides the terminal when it already has focus.
        if not panel_rows(n.state()[2], "claude"):
            n.cmd("ClaudeCodeOpen")
            time.sleep(0.3)
        n.lua(
            'for _,w in ipairs(vim.api.nvim_tabpage_list_wins(0)) do '
            'if vim.bo[vim.api.nvim_win_get_buf(w)].filetype=="claudecode" then '
            'vim.api.nvim_set_current_win(w) end end return 1'
        )
        n.normal()
    elif kind == "term":
        if not panel_rows(n.state()[2], "term"):
            n.cmd("ToggleTerm")
        else:
            n.lua(
                'for _,w in ipairs(vim.api.nvim_tabpage_list_wins(0)) do '
                'if vim.bo[vim.api.nvim_win_get_buf(w)].filetype=="toggleterm" then '
                'vim.api.nvim_set_current_win(w) end end return 1'
            )
        n.normal()
    elif kind == "qf":
        n.cmd('call setqflist([{"filename":"c.txt","lnum":7,"text":"hi"}]) | copen')
    elif kind == "trouble":
        n.lua(
            'vim.diagnostic.set(vim.api.nvim_create_namespace("paneltest"), vim.fn.bufnr("c.txt"), '
            '{{lnum=8, col=0, message="oops"}}) return 1'
        )
        n.cmd("Trouble diagnostics open focus=true")
    elif kind == "tree":
        n.cmd("NvimTreeFocus")
    elif kind == "help":
        if not panel_rows(n.state()[2], "help"):
            n.cmd("help help")
        else:
            n.lua(
                'for _,w in ipairs(vim.api.nvim_tabpage_list_wins(0)) do '
                'if vim.bo[vim.api.nvim_win_get_buf(w)].filetype=="help" then '
                'vim.api.nvim_set_current_win(w) end end return 1'
            )
    else:
        return False
    return True


def editor_jump(n):
    """Leave the editor on a.txt. d.txt's last cursor is line 42; the jump before a.txt is that spot."""
    n.lua(
        'for _,w in ipairs(vim.api.nvim_tabpage_list_wins(0)) do '
        'local b=vim.api.nvim_win_get_buf(w) '
        'if vim.api.nvim_win_get_config(w).relative=="" and vim.bo[b].buftype=="" '
        'and vim.bo[b].filetype~="NvimTree" then vim.api.nvim_set_current_win(w) break end end return 1'
    )
    n.cmd("edit b.txt")
    n.cmd("edit d.txt")
    n.cmd("normal! 42G")
    n.cmd("edit a.txt")


def click_tab(n, name):
    col = n.lua(
        'local name="%s" local s="" for c=1,vim.o.columns do s=s..vim.fn.nr2char(vim.fn.screenchar(1,c)) end '
        'local i=s:find(name,1,true) if not i then return 0 end '
        'return vim.fn.strchars(s:sub(1, i+math.floor(#name/2)-1))' % name
    )
    try:
        col = int(col or "0")
    except ValueError:
        return False
    if col <= 0:
        return False
    n.keys("\x1b[<0;%d;1M" % col, 0.05)
    n.keys("\x1b[<0;%d;1m" % col, 0.4)
    return True


def act(n, kind, action):
    if action in ("ctrl-o", "ctrl-6", "edit"):
        editor_jump(n)
        if action != "edit":
            # A new split copies the editor jumplist and the alternate file.
            reopen(n, kind)
    if not focus(n, kind):
        return "could not focus " + kind, None, None
    panels = panel_rows(n.state()[2], kind)
    before = panels[0]["win"] if panels else None
    if action == "files":
        n.cmd("Telescope find_files")
        time.sleep(0.4)
        n.keys("d.txt", 0.6)
        n.keys("\r", 0.7)
    elif action == "buffers":
        n.cmd("Telescope buffers")
        time.sleep(0.4)
        n.keys("c.txt", 0.5)
        n.keys("\r", 0.6)
    elif action == "grep":
        n.cmd("Telescope live_grep")
        time.sleep(0.4)
        n.keys("line 17", 1.1)
        n.keys("\r", 0.8)
    elif action == "edit":
        n.keys(":e d.txt\r", 0.5)
    elif action == "buffer":
        n.keys(":b c.txt\r", 0.4)
    elif action == "find":
        n.keys(":find c.txt\r", 0.5)
    elif action == "ctrl-o":
        target = n.lua(
            'local list, idx = unpack(vim.fn.getjumplist()) '
            'local item = type(idx) == "number" and list[idx] or nil '
            'if type(item) ~= "table" then return "" end '
            'return vim.fn.fnamemodify(vim.api.nvim_buf_get_name(item.bufnr), ":t") .. ":" .. item.lnum'
        )
        n.keys("\x0f", 0.4)
        time.sleep(0.35)
        return None, before, target
    elif action == "ctrl-6":
        target = n.lua('return vim.fn.fnamemodify(vim.api.nvim_buf_get_name(vim.fn.bufnr(string.char(35))), ":t")')
        n.keys("\x1e", 0.4)
        time.sleep(0.35)
        return None, before, target
    elif action == "tab":
        n.lua('require("lazy").load({plugins={"bufferline.nvim"}}) return 1')
        time.sleep(0.3)
        if not click_tab(n, "b.txt"):
            return "tab label b.txt not on the tabline", before, None
    else:
        return "unknown action", before, None
    time.sleep(0.35)
    return None, before, None


def reopen(n, kind):
    if kind == "term":
        if panel_rows(n.state()[2], "term"):
            n.cmd("ToggleTerm")
        n.cmd("ToggleTerm")
    elif kind == "claude":
        # ClaudeCode toggles. Close, wait, then open so the new split copies
        # the editor jumplist instead of racing the close.
        n.cmd("ClaudeCodeClose")
        n.wait_lua(
            '(function() for _,w in ipairs(vim.api.nvim_list_wins()) do '
            'if vim.bo[vim.api.nvim_win_get_buf(w)].filetype=="claudecode" then return false end end '
            'return true end)()',
            3,
        )
        n.cmd("ClaudeCodeOpen")
        time.sleep(0.3)
    elif kind == "qf":
        n.cmd("cclose")
        n.cmd('call setqflist([{"filename":"c.txt","lnum":7,"text":"hi"}]) | copen')
    elif kind == "trouble":
        n.cmd("Trouble diagnostics close")
        n.cmd("Trouble diagnostics open focus=false")
    elif kind == "help":
        n.cmd("helpclose")
        n.cmd("help help")
    elif kind == "tree":
        n.cmd("NvimTreeClose")
        n.cmd("NvimTreeOpen")


def expect(action):
    if action == "files" or action == "edit":
        return "d.txt", 42 if action == "edit" else None
    if action in ("buffers", "buffer", "find"):
        return "c.txt", None
    if action == "grep":
        return None, 17
    if action == "ctrl-o":
        return "d.txt", 42
    if action == "ctrl-6":
        return "b.txt", None
    if action == "tab":
        return "b.txt", None
    return None, None


def judge(kind, action, mode, text, wins, before_id, override=None):
    # Opening help pushes its own jump, so Ctrl-O may stay on a help page.
    if kind == "help" and action == "ctrl-o":
        if not panel_rows(wins, "help"):
            return False, "help window gone"
        focused = [w for w in wins if w["focus"]]
        if not focused:
            return False, "no focus"
        if focused[0]["ft"] == "help" or focused[0]["bt"] == "help":
            return mode in ("n", "nt"), "stayed in help"
        if focused[0]["bt"] == "" and mode == "n":
            return True, "left help for " + focused[0]["name"]
        return False, "focus %s mode %s" % (focused[0]["ft"], mode)
    name, line = expect(action)
    if override:
        jumped = override.split(":")
        name = jumped[0]
        line = int(jumped[1]) if len(jumped) > 1 and jumped[1].isdigit() else None
    panels = panel_rows(wins, kind)
    if not panels:
        return False, "panel window is gone"
    # Trouble and nvim-tree rebuild their window when the file changes.
    if before_id and kind not in ("tree", "trouble") and all(p["win"] != before_id for p in panels):
        return False, "panel window id changed"
    focused = [w for w in wins if w["focus"]]
    if len(focused) != 1:
        return False, "focus count %d" % len(focused)
    here = focused[0]
    if here["bt"] != "" or here["ft"] in ("NvimTree", "toggleterm", "claudecode", "qf", "trouble", "help") or here["ft"].startswith("dapui_"):
        return False, "focus in %s/%s" % (here["ft"], here["name"])
    if name and here["name"] != name:
        return False, "focused %s, wanted %s" % (here["name"], name)
    if line is not None and here["line"] != line:
        return False, "line %s wanted %s (%s)" % (here["line"], line, text)
    if action == "grep" and "line 17" not in text:
        return False, "cursor text %r" % text
    if mode != "n":
        return False, "mode %s" % mode
    return True, here["name"]


def run_matrix(work):
    fails = []
    passed = 0
    for kind in PANELS:
        state = os.path.join(work, "state-" + kind)
        sock = os.path.join(work, kind + ".sock")
        os.makedirs(state, exist_ok=True)
        n = Nvim(work, state, sock)
        try:
            if kind == "claude":
                ok = n.lua(
                    'require("lazy").load({plugins={"claudecode.nvim"}}) '
                    'require("claudecode").setup({env={}, terminal_cmd="cat", '
                    'terminal={provider="snacks", split_side="right"}}) '
                    'vim.cmd("ClaudeCode") return 1'
                )
                time.sleep(0.8)
                if ok != "1" or not panel_rows(n.state()[2], "claude"):
                    fails.append("claude: panel did not open")
                    continue
                name = n.lua(
                    'for _,w in ipairs(vim.api.nvim_list_wins()) do local b=vim.api.nvim_win_get_buf(w) '
                    'if vim.bo[b].filetype=="claudecode" then return vim.api.nvim_buf_get_name(b) end end return ""'
                )
                if "claude" in name and "cat" not in name:
                    fails.append("claude: terminal is %s" % name)
                    continue
            for action in ACTIONS:
                label = "%s x %s" % (kind, action)
                try:
                    err, before, override = act(n, kind, action)
                    mode, text, wins = n.state()
                    ok, detail = (False, err) if err else judge(kind, action, mode, text, wins, before, override)
                    # before_id was taken after the action above; judge only checks it is still there.
                    if ok:
                        passed += 1
                        print("PASS: %s (%s)" % (label, detail), flush=True)
                    else:
                        fails.append(label)
                        print("FAIL: %s (%s)" % (label, detail), flush=True)
                        print("    " + (text or "").replace("\n", " ")[:160], flush=True)
                except Exception as exc:
                    fails.append(label)
                    print("FAIL: %s (%s)" % (label, exc), flush=True)
        finally:
            n.kill()
    return passed, fails


def run_extras(work):
    fails = []
    passed = 0

    def check(name, ok, detail):
        nonlocal passed
        if ok:
            passed += 1
            print("PASS: %s (%s)" % (name, detail), flush=True)
        else:
            fails.append(name)
            print("FAIL: %s (%s)" % (name, detail), flush=True)

    state = os.path.join(work, "state-extra")
    os.makedirs(state, exist_ok=True)
    n = Nvim(work, state, os.path.join(work, "extra.sock"))
    try:
        # Before any extra splits. :q only restores the previous file when this
        # is the last file window; a leftover split makes the result look like a miss.
        n.lua(
            'local target for _,w in ipairs(vim.api.nvim_tabpage_list_wins(0)) do local b=vim.api.nvim_win_get_buf(w) '
            'if vim.api.nvim_win_get_config(w).relative=="" and vim.bo[b].buftype=="" and vim.bo[b].filetype~="NvimTree" '
            'then target=w break end end '
            'vim.api.nvim_set_current_win(target) vim.cmd("edit b.txt") vim.cmd("edit a.txt") '
            'if vim.fn.fnamemodify(vim.api.nvim_buf_get_name(0), ":t") ~= "a.txt" then return "not-a" end '
            'vim.cmd("quit") return "quit"'
        )
        time.sleep(0.4)
        _, _, wins = n.state()
        names = [w["name"] for w in wins]
        check("quit shows the previous file", "b.txt" in names and panel_rows(wins, "tree"), " ".join(names))

        n.cmd("ToggleTerm")
        n.normal()
        job = n.lua(
            'for _,b in ipairs(vim.api.nvim_list_bufs()) do if vim.bo[b].filetype=="toggleterm" then '
            'local j=vim.b[b].terminal_job_id or 0 if j>0 then return j end end end return 0'
        )
        n.keys(":e d.txt\r", 0.5)
        time.sleep(0.3)
        still = n.lua("return vim.fn.jobwait({%s}, 0)[1]" % job)
        mode, text, wins = n.state()
        term = panel_rows(wins, "term")
        focused = [w for w in wins if w["focus"]]
        check(
            "terminal job survives :e",
            job not in ("0", "TIMEOUT", "") and still == "-1" and term and focused and focused[0]["name"] == "d.txt" and mode == "n",
            "job %s wait %s mode %s" % (job, still, mode),
        )
        n.lua('vim.cmd({ cmd = "ToggleTerm", count = 2 }) return 1')
        time.sleep(0.5)
        n.normal()
        nums = n.lua(
            'local s={} for _,w in ipairs(vim.api.nvim_tabpage_list_wins(0)) do local b=vim.api.nvim_win_get_buf(w) '
            'if vim.bo[b].filetype=="toggleterm" then s[#s+1]=tostring(vim.b[b].toggle_number) end end '
            'return table.concat(s, ",")'
        )
        alive = n.lua("return vim.fn.jobwait({%s}, 0)[1]" % job)
        check(
            "2ToggleTerm switches terminal",
            nums and "2" in nums.split(",") and alive == "-1",
            "terms %s job %s" % (nums, alive),
        )

        editor_jump(n)
        n.cmd("vsplit b.txt")
        ids = n.lua(
            'local a,b for _,w in ipairs(vim.api.nvim_tabpage_list_wins(0)) do local buf=vim.api.nvim_win_get_buf(w) '
            'local nm=vim.fn.fnamemodify(vim.api.nvim_buf_get_name(buf),":t") '
            'if nm=="a.txt" then a=w elseif nm=="b.txt" then b=w end end return (a or 0)..","..(b or 0)'
        )
        awin, bwin = [int(x) for x in ids.split(",")]
        focus(n, "term")
        n.keys(":e d.txt\r", 0.5)
        time.sleep(0.3)
        mode, _, wins = n.state()
        by = {w["win"]: w for w in wins}
        check(
            "two splits use the last one",
            bwin in by and by[bwin]["name"] == "d.txt" and by[bwin]["focus"] and awin in by and by[awin]["name"] == "a.txt"
            and panel_rows(wins, "term") and mode == "n",
            "a=%s b=%s" % (by.get(awin, {}).get("name"), by.get(bwin, {}).get("name")),
        )

        n.lua(
            'vim.fn.setqflist({}, " ", {title="paneltest", items={{filename="d.txt", lnum=42, text="hit"}}}) '
            'vim.cmd("copen") vim.cmd("normal! gg") vim.api.nvim_feedkeys("\\r", "n", false) return 1'
        )
        time.sleep(0.4)
        mode, text, wins = n.state()
        focused = [w for w in wins if w["focus"]]
        qf = panel_rows(wins, "qf")
        check(
            "quickfix Enter",
            qf and focused and focused[0]["name"] == "d.txt" and focused[0]["line"] == 42 and mode == "n",
            "line %s qf %s" % (focused[0]["line"] if focused else None, bool(qf)),
        )
        if qf:
            check(
                "quickfix keeps its options",
                qf[0]["wfh"] and qf[0]["title"] != "" and focused and not focused[0]["wfh"] and focused[0]["title"] == "",
                "wfh %s title %r editor wfh %s" % (qf[0]["wfh"], qf[0]["title"], focused[0]["wfh"] if focused else None),
            )

        n.lua(
            'vim.diagnostic.set(vim.api.nvim_create_namespace("paneltest"), vim.fn.bufnr("c.txt"), '
            '{{lnum=16, col=0, message="oops"}}) return 1'
        )
        n.cmd("Trouble diagnostics open focus=true")
        time.sleep(0.4)
        # Land on the diagnostic row, then Enter.
        n.lua(
            'local buf=vim.api.nvim_get_current_buf() local n=vim.api.nvim_buf_line_count(buf) '
            'for i=1,n do local s=vim.api.nvim_buf_get_lines(buf,i-1,i,false)[1] or "" '
            'if s:find("oops",1,true) then vim.api.nvim_win_set_cursor(0,{i,0}) return i end end return 0'
        )
        n.keys("\r", 0.5)
        mode, _, wins = n.state()
        focused = [w for w in wins if w["focus"]]
        check(
            "Trouble Enter",
            panel_rows(wins, "trouble") and focused and focused[0]["name"] == "c.txt" and focused[0]["line"] == 17 and mode == "n",
            "got %s:%s" % (focused[0]["name"] if focused else None, focused[0]["line"] if focused else None),
        )

        # No file window: unlist files so close.lua does not reopen one, then close them.
        n.lua(
            'for _,b in ipairs(vim.api.nvim_list_bufs()) do if vim.bo[b].buftype=="" and vim.bo[b].filetype~="NvimTree" '
            'then vim.bo[b].buflisted=false end end '
            'for _,w in ipairs(vim.api.nvim_tabpage_list_wins(0)) do local b=vim.api.nvim_win_get_buf(w) '
            'if vim.api.nvim_win_get_config(w).relative=="" and vim.bo[b].buftype=="" and vim.bo[b].filetype~="NvimTree" '
            'then pcall(vim.api.nvim_win_close,w,true) end end return 1'
        )
        time.sleep(0.2)
        focus(n, "term")
        n.keys(":e d.txt\r", 0.5)
        time.sleep(0.3)
        mode, _, wins = n.state()
        focused = [w for w in wins if w["focus"]]
        check(
            "no file window creates one",
            panel_rows(wins, "term") and focused and focused[0]["name"] == "d.txt" and focused[0]["bt"] == "" and mode == "n",
            "focus %s" % (focused[0]["name"] if focused else None),
        )

        n.cmd("botright 8new")
        plain = n.lua("vim.cmd('terminal') vim.cmd('stopinsert') return vim.api.nvim_get_current_win()")
        n.cmd("edit d.txt")
        time.sleep(0.2)
        mode, _, wins = n.state()
        by = {w["win"]: w for w in wins}
        pw = int(plain) if str(plain).isdigit() else 0
        check(
            "plain terminal is not guarded",
            pw in by and by[pw]["name"] == "d.txt" and by[pw]["bt"] == "",
            "win %s is %s" % (pw, by.get(pw, {}).get("name")),
        )

        n.cmd("botright 8new")
        dap = n.lua(
            'local win=vim.api.nvim_get_current_win() local b=vim.api.nvim_create_buf(false, true) '
            'vim.bo[b].filetype="dapui_stacks" vim.bo[b].buftype="nofile" '
            'vim.api.nvim_win_set_buf(win, b) vim.wo[win].winfixheight=true vim.wo[win].number=false '
            'vim.wo[win].winbar="DAP" return win'
        )
        n.cmd("edit d.txt")
        time.sleep(0.3)
        mode, _, wins = n.state()
        by = {w["win"]: w for w in wins}
        dw = int(dap) if str(dap).isdigit() else 0
        panel = by.get(dw)
        focused = [w for w in wins if w["focus"]]
        check(
            "dapui panel keeps the file out",
            panel and panel["ft"] == "dapui_stacks" and panel["wfh"] and not panel["num"] and panel["winbar"] == "DAP"
            and focused and focused[0]["name"] == "d.txt" and focused[0]["win"] != dw and not focused[0]["wfh"]
            and focused[0]["num"] and mode == "n",
            "panel %s focus %s" % (panel["ft"] if panel else None, focused[0]["name"] if focused else None),
        )
    finally:
        n.kill()
    return passed, fails


def main():
    if not shutil.which("rg"):
        print("FAIL: ripgrep (rg) is required for live_grep")
        return 1
    work = tempfile.mkdtemp(prefix="nvim-panels-")
    try:
        with open(os.path.join(work, "_helper.lua"), "w") as fh:
            fh.write(HELPER)
        for name in ("a.txt", "b.txt", "c.txt", "d.txt"):
            with open(os.path.join(work, name), "w") as fh:
                for i in range(1, 51):
                    fh.write("line %d\n" % i)
        started = time.time()
        passed, fails = run_matrix(work)
        extra_p, extra_f = run_extras(work)
        passed += extra_p
        fails += extra_f
        print("\n%d passed, %d failed, %.0fs" % (passed, len(fails), time.time() - started))
        if fails:
            print("Failed: " + ", ".join(fails))
            return 1
        return 0
    finally:
        shutil.rmtree(work, ignore_errors=True)


if __name__ == "__main__":
    sys.exit(main())
