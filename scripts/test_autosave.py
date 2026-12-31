#!/usr/bin/env python3
"""Autosave named files, and show external edits in open buffers.

Drives a real Neovim through a pty with the full config. Temp project,
temp XDG_STATE_HOME. Prints PASS/FAIL and exits non-zero on failure.
"""
import fcntl
import json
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

HELPER = r"""
function _G.AutoBuf(tail)
  for _, b in ipairs(vim.api.nvim_list_bufs()) do
    if vim.api.nvim_buf_is_loaded(b) and vim.fn.fnamemodify(vim.api.nvim_buf_get_name(b), ":t") == tail then
      return b
    end
  end
  return -1
end

function _G.AutoSnap(tail)
  local b = AutoBuf(tail)
  if b < 0 then
    return vim.json.encode({ ok = false })
  end
  local view
  for _, w in ipairs(vim.api.nvim_list_wins()) do
    if vim.api.nvim_win_get_buf(w) == b and vim.api.nvim_win_get_config(w).relative == "" then
      view = vim.api.nvim_win_call(w, vim.fn.winsaveview)
      break
    end
  end
  local mode = vim.api.nvim_get_mode().mode
  return vim.json.encode({
    ok = true,
    line = vim.api.nvim_buf_get_lines(b, 0, 1, false)[1] or "",
    mod = vim.bo[b].modified and true or false,
    ft = vim.bo[b].filetype,
    bt = vim.bo[b].buftype,
    ro = vim.bo[b].readonly and true or false,
    view = view,
    mode = mode,
    pum = vim.fn.pumvisible(),
    cur = vim.api.nvim_get_current_buf() == b,
    msg = vim.api.nvim_exec2("messages", { output = true }).output or "",
  })
end
"""


def atomic_write(path, text):
    tmp = path + ".tmpwrite"
    with open(tmp, "w") as fh:
        fh.write(text)
    os.rename(tmp, path)


class Nvim:
    def __init__(self, work, state, sock, files):
        self.sock = sock
        self.chunks = []
        self.alive = False
        if os.path.exists(sock):
            os.remove(sock)
        self.pid, self.fd = pty.fork()
        if self.pid == 0:
            os.chdir(work)
            os.environ.update(TERM="xterm-256color", XDG_STATE_HOME=state, NVIM_NERD_FONT="0")
            helper = os.path.join(work, "_helper.lua")
            os.execvp(
                "nvim",
                ["nvim", "-i", "NONE", "--listen", sock, "--cmd", "luafile " + helper, *files],
            )
        fcntl.ioctl(self.fd, termios.TIOCSWINSZ, struct.pack("HHHH", 40, 160, 0, 0))
        threading.Thread(target=self._drain, daemon=True).start()
        self.alive = True
        self.wait_lua("vim.v.vim_did_enter == 1 and AutoBuf('plain.txt') > 0", 30)

    def _drain(self):
        try:
            while True:
                data = os.read(self.fd, 65536)
                if not data:
                    break
                self.chunks.append(data)
                if sum(len(c) for c in self.chunks) > 400000:
                    self.chunks = self.chunks[-8:]
        except OSError:
            pass

    def screen_text(self):
        return b"".join(self.chunks).decode("utf-8", "replace")

    def lua(self, code, timeout=8):
        expr = "luaeval('(function() %s end)()')" % code.replace("'", "''")
        try:
            result = subprocess.run(
                ["nvim", "--server", self.sock, "--remote-expr", expr],
                capture_output=True, text=True, timeout=timeout,
            )
        except subprocess.TimeoutExpired:
            return "TIMEOUT"
        return (result.stdout + result.stderr).strip()

    def wait_lua(self, code, timeout):
        end = time.time() + timeout
        while time.time() < end:
            if self.lua("return (%s) and 1 or 0" % code) == "1":
                return True
            time.sleep(0.05)
        return False

    def keys(self, data, pause=0.15):
        os.write(self.fd, data if isinstance(data, bytes) else data.encode())
        time.sleep(pause)

    def snap(self, tail):
        raw = self.lua("return AutoSnap('%s')" % tail, timeout=4)
        if raw == "TIMEOUT":
            return {"ok": False, "timeout": True, "line": "", "msg": "", "mode": "?"}
        try:
            return json.loads(raw)
        except json.JSONDecodeError:
            return {"ok": False, "raw": raw, "line": "", "msg": "", "mode": "?"}

    def focus(self, tail):
        got = self.lua(
            "local b = AutoBuf('%s') if b < 0 then vim.cmd('edit %s') b = AutoBuf('%s') end "
            "for _, w in ipairs(vim.api.nvim_list_wins()) do "
            "if vim.api.nvim_win_get_buf(w) == b and vim.api.nvim_win_get_config(w).relative == '' then "
            "vim.api.nvim_set_current_win(w) return 1 end end "
            "vim.cmd('edit %s') return 1" % (tail, tail, tail, tail)
        )
        return got == "1"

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


def noisy(text):
    bad = ("W11:", "W12:", "W13:", "Press ENTER", "press enter", "Do you really want to write")
    return [mark for mark in bad if mark in text]


def run(work):
    fails = []
    passed = 0

    def check(name, ok, detail=""):
        nonlocal passed
        if ok:
            passed += 1
            print("PASS: %s%s" % (name, (" (%s)" % detail) if detail else ""), flush=True)
        else:
            fails.append(name)
            print("FAIL: %s%s" % (name, (" (%s)" % detail) if detail else ""), flush=True)

    state = os.path.join(work, "state")
    os.makedirs(state, exist_ok=True)
    files = ["plain.txt", "typed.txt", "undo.txt", "fmt.lua", "long.txt", "conflict.txt", "conflict2.txt", "gone.txt", "COMMIT_EDITMSG", "ro.txt"]
    n = Nvim(work, state, os.path.join(work, "autosave.sock"), files)
    try:
        # Switching off a modified buffer must not stop the run with a save prompt.
        n.lua("vim.o.hidden = true return 1")
        check("autosave starts on", n.lua("return vim.g.autosave == true and 1 or 0") == "1", "vim.g.autosave")
        mapped = n.lua('return vim.fn.maparg("<leader>ua", "n") ~= "" and 1 or 0')
        check("leader ua is mapped", mapped == "1", mapped)

        # Normal-mode edit is saved after the idle delay, cursor stays, no "written" banner.
        n.focus("plain.txt")
        before = n.snap("plain.txt")
        n.keys("0rZ")
        saved = n.wait_lua(
            'AutoBuf("plain.txt") > 0 and vim.bo[AutoBuf("plain.txt")].modified == false '
            'and vim.api.nvim_buf_get_lines(AutoBuf("plain.txt"), 0, 1, false)[1] == "Zlpha"',
            4,
        )
        snap = n.snap("plain.txt")
        disk = open(os.path.join(work, "plain.txt")).read()
        msg = snap.get("msg") or ""
        check(
            "normal idle save",
            saved and disk == "Zlpha\n" and snap.get("mod") is False and snap.get("mode") == "n"
            and snap.get("view") and before.get("view")
            and snap["view"]["lnum"] == before["view"]["lnum"] and snap["view"]["col"] == before["view"]["col"]
            and "written" not in msg.lower(),
            "disk %r mode %s mod %s" % (disk, snap.get("mode"), snap.get("mod")),
        )

        # Insert-mode save stays in insert and does not move the cursor.
        n.focus("typed.txt")
        n.keys("0f iXYZ", 0.2)
        typed_at = n.snap("typed.txt")
        n.wait_lua(
            'vim.api.nvim_buf_get_lines(AutoBuf("typed.txt"), 0, 1, false)[1] == "helloXYZ world" '
            'and vim.bo[AutoBuf("typed.txt")].modified == false',
            4,
        )
        held = n.snap("typed.txt")
        disk = open(os.path.join(work, "typed.txt")).read()
        check(
            "insert idle save stays in insert",
            disk == "helloXYZ world\n" and str(held.get("mode", "")).startswith("i")
            and held.get("view") == typed_at.get("view") and held.get("line") == "helloXYZ world",
            "disk %r mode %s view %s -> %s" % (disk, held.get("mode"), typed_at.get("view"), held.get("view")),
        )

        # Popup stays open across that save.
        n.keys("Q", 0.05)
        opened = n.lua('vim.fn.complete(vim.fn.col("."), {"hello", "world"}) return vim.fn.pumvisible()', timeout=4)
        menu_saved = n.wait_lua(
            'vim.api.nvim_buf_get_lines(AutoBuf("typed.txt"), 0, 1, false)[1] == "helloXYZQ world" '
            'and vim.bo[AutoBuf("typed.txt")].modified == false',
            4,
        )
        pum = n.snap("typed.txt")
        check(
            "insert save keeps the completion menu",
            menu_saved and opened == "1" and pum.get("pum") == 1 and str(pum.get("mode", "")).startswith("i")
            and open(os.path.join(work, "typed.txt")).read() == "helloXYZQ world\n",
            "saved %s opened %s pum %s mode %s" % (menu_saved, opened, pum.get("pum"), pum.get("mode")),
        )
        n.keys("\x1b", 0.1)

        # One undo reverts the whole insert, including text typed after an autosave.
        n.focus("undo.txt")
        n.keys("gg0iONE", 0.15)
        mid = n.wait_lua(
            'vim.api.nvim_buf_get_lines(AutoBuf("undo.txt"), 0, 1, false)[1] == "ONEbase" '
            'and vim.bo[AutoBuf("undo.txt")].modified == false and vim.api.nvim_get_mode().mode:find("^i") ~= nil',
            4,
        )
        n.keys("TWO\x1b", 0.15)
        n.keys("u", 0.2)
        undone = n.snap("undo.txt")
        check(
            "one undo reverts one insert",
            mid and undone.get("line") == "base",
            "mid-save %s line %r mode %s" % (mid, undone.get("line"), undone.get("mode")),
        )

        # Autosave does not format. A manual :w does.
        n.lua('require("lazy").load({plugins={"conform.nvim"}}) return 1', timeout=20)
        n.focus("fmt.lua")
        n.keys("0f1r2")
        n.wait_lua(
            'vim.bo[AutoBuf("fmt.lua")].modified == false '
            'and vim.api.nvim_buf_get_lines(AutoBuf("fmt.lua"), 0, 1, false)[1] == "local x=2"',
            4,
        )
        disk = open(os.path.join(work, "fmt.lua")).read()
        check("autosave does not format", disk == "local x=2\n", "disk %r" % disk)
        n.keys("0f2r3", 0.05)
        n.keys(":w\r", 0.8)
        disk = open(os.path.join(work, "fmt.lua")).read()
        check("manual write formats", disk == "local x = 3\n", "disk %r" % disk)

        # External edit while a terminal window is in terminal mode.
        n.focus("long.txt")
        n.lua(
            'vim.cmd("edit long.txt") '
            'vim.api.nvim_win_set_cursor(0, {50, 2}) '
            'vim.fn.winrestview({topline=40, lnum=50, col=2, coladd=0, curswant=2, leftcol=0, skipcol=0, topfill=0}) '
            'return 1'
        )
        n.lua('vim.cmd("botright 8new") vim.cmd("terminal") vim.cmd("startinsert") return 1', timeout=8)
        time.sleep(0.3)
        term = n.lua('return vim.api.nvim_get_mode().mode .. " " .. vim.bo.buftype', timeout=4)
        view_before = n.snap("long.txt").get("view") or {}
        long_path = os.path.join(work, "long.txt")
        lines = open(long_path).read().splitlines(keepends=True)
        lines[0] = "EXTERNAL\n"
        atomic_write(long_path, "".join(lines))
        seen = n.wait_lua('vim.api.nvim_buf_get_lines(AutoBuf("long.txt"), 0, 1, false)[1] == "EXTERNAL"', 2.5)
        after = n.snap("long.txt")
        view = after.get("view") or {}
        mode_after = n.lua("return vim.api.nvim_get_mode().mode", timeout=4)
        noise = noisy(n.screen_text()) + noisy(after.get("msg") or "")
        check(
            "external edit reloads in terminal mode",
            seen and term.startswith("t ") and mode_after.startswith("t")
            and view.get("lnum") == view_before.get("lnum") and view.get("col") == view_before.get("col")
            and view.get("topline") == view_before.get("topline") and not noise and not after.get("timeout"),
            "term %r mode %r view %s -> %s noise %s" % (term, mode_after, view_before, view, noise),
        )

        def conflict(tail, disk_text, typed):
            n.focus(tail)
            n.lua('vim.cmd("messages clear") return 1')
            n.keys(typed, 0.1)
            atomic_write(os.path.join(work, tail), disk_text)
            # Past the debounce, and long enough that a repeating timer would warn again.
            time.sleep(2.4)
            snap = n.snap(tail)
            disk = open(os.path.join(work, tail)).read()
            msg = snap.get("msg") or ""
            return snap, disk, msg

        snap, disk, msg = conflict("conflict.txt", "from-disk\n", "A-MINE\x1b")
        warnings = msg.count("keeps your edits")
        time.sleep(1.2)
        later = n.snap("conflict.txt")
        warnings_later = (later.get("msg") or "").count("keeps your edits")
        noise = noisy(n.screen_text()) + noisy(msg)
        check(
            "conflict keeps both sides and warns once",
            snap.get("line") == "original-MINE" and snap.get("mod") is True and disk == "from-disk\n"
            and warnings == 1 and warnings_later == 1
            and "conflict.txt" in msg and ":w!" in msg and ":e!" in msg
            and not noise and not snap.get("timeout") and later.get("mode") != "?",
            "line %r disk %r warns %s/%s mode %s" % (snap.get("line"), disk, warnings, warnings_later, snap.get("mode")),
        )
        # A plain :w must not overwrite the disk copy.
        n.keys(":w\r", 0.4)
        n.keys("n", 0.3)
        disk = open(os.path.join(work, "conflict.txt")).read()
        check("manual write does not overwrite a conflict", disk == "from-disk\n", "disk %r" % disk)
        n.keys(":w!\r", 0.4)
        disk = open(os.path.join(work, "conflict.txt")).read()
        snap = n.snap("conflict.txt")
        check(
            ":w! resolves the conflict",
            disk == "original-MINE\n" and snap.get("mod") is False,
            "disk %r mod %s" % (disk, snap.get("mod")),
        )
        n.keys("A!\x1b", 0.1)
        n.wait_lua(
            'vim.bo[AutoBuf("conflict.txt")].modified == false '
            'and vim.api.nvim_buf_get_lines(AutoBuf("conflict.txt"), 0, 1, false)[1] == "original-MINE!"',
            4,
        )
        disk = open(os.path.join(work, "conflict.txt")).read()
        check("autosave resumes after :w!", disk == "original-MINE!\n", "disk %r" % disk)

        snap, disk, msg = conflict("conflict2.txt", "disk-wins\n", "A-MINE\x1b")
        check(
            "second conflict warns once",
            snap.get("line") == "original-MINE" and disk == "disk-wins\n" and msg.count("keeps your edits") == 1
            and not snap.get("timeout"),
            "line %r disk %r warns %s" % (snap.get("line"), disk, msg.count("keeps your edits")),
        )
        n.keys(":e!\r", 0.4)
        snap = n.snap("conflict2.txt")
        check(
            ":e! loads the disk version",
            snap.get("line") == "disk-wins" and snap.get("mod") is False,
            "line %r mod %s" % (snap.get("line"), snap.get("mod")),
        )
        n.keys("A-NEW\x1b", 0.1)
        n.wait_lua(
            'vim.bo[AutoBuf("conflict2.txt")].modified == false '
            'and vim.api.nvim_buf_get_lines(AutoBuf("conflict2.txt"), 0, 1, false)[1] == "disk-wins-NEW"',
            4,
        )
        disk = open(os.path.join(work, "conflict2.txt")).read()
        check("autosave resumes after :e!", disk == "disk-wins-NEW\n", "disk %r" % disk)

        # A deleted file is not created again. The buffer is kept, with one warning.
        n.focus("gone.txt")
        n.lua('vim.cmd("messages clear") return 1')
        os.remove(os.path.join(work, "gone.txt"))
        n.keys("A-EDIT", 0.1)
        time.sleep(2.2)
        snap = n.snap("gone.txt")
        exists = os.path.exists(os.path.join(work, "gone.txt"))
        msg = snap.get("msg") or ""
        check(
            "deleted file is not recreated",
            not exists and snap.get("line") == "keep-EDIT" and msg.count("keeps your edits") == 1 and not snap.get("timeout"),
            "exists %s line %r warns %s" % (exists, snap.get("line"), msg.count("keeps your edits")),
        )

        # A new, never-saved file is not created.
        n.lua('vim.cmd("edit brandnew.txt") return vim.bo.buftype == "" and vim.fn.filereadable("brandnew.txt") == 0 and 1 or 0')
        n.keys("inever saved\x1b", 0.1)
        time.sleep(2.2)
        brand = os.path.join(work, "brandnew.txt")
        check("new file is not created", not os.path.exists(brand), "exists %s" % os.path.exists(brand))

        n.focus("COMMIT_EDITMSG")
        ft = n.lua('return vim.bo[AutoBuf("COMMIT_EDITMSG")].filetype')
        before = open(os.path.join(work, "COMMIT_EDITMSG")).read()
        n.keys("A extra\x1b", 0.1)
        time.sleep(2.2)
        disk = open(os.path.join(work, "COMMIT_EDITMSG")).read()
        check("gitcommit is not autosaved", ft == "gitcommit" and disk == before, "ft %s disk %r" % (ft, disk))

        n.focus("ro.txt")
        n.lua('vim.bo[AutoBuf("ro.txt")].readonly = true return 1')
        before = open(os.path.join(work, "ro.txt")).read()
        n.keys("Ax\x1b", 0.1)
        time.sleep(2.2)
        disk = open(os.path.join(work, "ro.txt")).read()
        check("readonly is not autosaved", disk == before, "disk %r" % disk)

        proposal = os.path.join(work, "proposal.txt")
        with open(proposal, "w") as fh:
            fh.write("sentinel\n")
        n.lua(
            'vim.cmd("enew") vim.api.nvim_buf_set_name(0, %s) vim.bo.buftype = "acwrite" '
            'vim.bo.modifiable = true vim.b.claudecode_diff_tab_name = "pending" '
            'vim.api.nvim_buf_set_lines(0, 0, -1, false, {"PROPOSAL"}) vim.bo.modified = true '
            'vim.g.autosave_write_hit = 0 '
            'vim.api.nvim_create_autocmd("BufWriteCmd", { buffer = 0, callback = function() '
            'vim.g.autosave_write_hit = vim.g.autosave_write_hit + 1 end }) return 1'
            % json.dumps(proposal)
        )
        n.keys("A!\x1b", 0.1)
        time.sleep(2.2)
        hit = n.lua("return vim.g.autosave_write_hit or 0")
        disk = open(proposal).read()
        check(
            "acwrite proposal is not written",
            hit == "0" and disk == "sentinel\n",
            "hit %s disk %r" % (hit, disk),
        )

        # Leaving a buffer saves it, but not when the user threw the edits away.
        n.lua('vim.cmd("edit left.txt") vim.cmd("normal! xx") vim.cmd("buffer plain.txt") return 1')
        time.sleep(0.4)
        disk = open(os.path.join(work, "left.txt")).read()
        check("leaving a buffer saves it", disk == "ig\n", "disk %r" % disk)
        n.lua('vim.cmd("edit dropped.txt") vim.cmd("normal! xx") vim.cmd("bdelete!") return 1')
        time.sleep(1.5)
        disk = open(os.path.join(work, "dropped.txt")).read()
        check("discarded edits are not saved", disk == "orig\n", "disk %r" % disk)

        # Toggle off: edits stay unsaved, an external change still reloads.
        n.focus("plain.txt")
        n.keys(" ua", 0.3)
        flag = n.lua("return vim.g.autosave == false and 1 or 0")
        before = open(os.path.join(work, "plain.txt")).read()
        n.keys("0rQ", 0.1)
        time.sleep(2.2)
        disk = open(os.path.join(work, "plain.txt")).read()
        check("toggle off stops saving", flag == "1" and disk == before, "flag %s disk %r before %r" % (flag, disk, before))
        # Leave the buffer clean so the watcher is allowed to reload it, without :w (that would be a save).
        n.lua('vim.cmd("edit! plain.txt") return 1')
        lines = open(os.path.join(work, "plain.txt")).read().splitlines(keepends=True)
        lines[0] = "RELOADED\n"
        atomic_write(os.path.join(work, "plain.txt"), "".join(lines))
        seen = n.wait_lua('vim.api.nvim_buf_get_lines(AutoBuf("plain.txt"), 0, 1, false)[1] == "RELOADED"', 2.5)
        check("toggle off still reloads", seen, "line %r" % n.snap("plain.txt").get("line"))

        n.lua("vim.g.autosave = true return 1")
        n.focus("dropped.txt")
        n.keys("0xx:qa!\r", 1.5)
        disk = open(os.path.join(work, "dropped.txt")).read()
        check("quitting with ! does not save", disk == "orig\n", "disk %r" % disk)
    finally:
        n.kill()
    print("\n%d passed, %d failed" % (passed, len(fails)))
    if fails:
        print("Failed: " + ", ".join(fails))
        return 1
    return 0


def main():
    work = tempfile.mkdtemp(prefix="nvim-autosave-")
    try:
        with open(os.path.join(work, "_helper.lua"), "w") as fh:
            fh.write(HELPER)
        samples = {
            "plain.txt": "alpha\n",
            "typed.txt": "hello world\n",
            "undo.txt": "base\n",
            "fmt.lua": "local x=1\n",
            "conflict.txt": "original\n",
            "conflict2.txt": "original\n",
            "gone.txt": "keep\n",
            "COMMIT_EDITMSG": "subject\n",
            "ro.txt": "locked\n",
            "left.txt": "orig\n",
            "dropped.txt": "orig\n",
        }
        for name, text in samples.items():
            with open(os.path.join(work, name), "w") as fh:
                fh.write(text)
        with open(os.path.join(work, "long.txt"), "w") as fh:
            for i in range(1, 81):
                fh.write("L%02d\n" % i)
        return run(work)
    finally:
        shutil.rmtree(work, ignore_errors=True)


if __name__ == "__main__":
    sys.exit(main())
