#!/usr/bin/env bash
# Per-folder session restore. Temp project + temp XDG_STATE_HOME (real sessions stay put).
# Prints PASS/FAIL per check and exits non-zero if any check fails.
set -u

FAILS=0
pass() { printf 'PASS: %s\n' "$1"; }
fail() { printf 'FAIL: %s\n' "$1"; FAILS=$((FAILS + 1)); }

TMP=$(mktemp -d "${TMPDIR:-/tmp}/nvim-session-test.XXXXXX")
STATE="$TMP/state"
PROJ="$TMP/proj"
OTHER="$TMP/other"
DRIVE="$TMP/drive.lua"
NVIM_PIDS=""
mkdir -p "$PROJ" "$OTHER" "$STATE"

cleanup() {
  # shellcheck disable=SC2086
  if [ -n "$NVIM_PIDS" ]; then
    kill $NVIM_PIDS 2>/dev/null || true
  fi
  rm -rf "$TMP"
}
trap cleanup EXIT

printf '1\n2\n3\n4\n5\n' >"$PROJ/a.lua"
printf '1\n2\n3\n4\n5\n' >"$PROJ/b.py"
printf '1\n2\n3\n4\n5\n' >"$PROJ/c.txt"
# Root marker so lua_ls attaches. Proves FileType ran, not just a saved 'filetype'.
printf '{}\n' >"$PROJ/.luarc.json"

cat >"$DRIVE" <<'LUA'
local mode = vim.env.SESSION_TEST_MODE or ""
local report_path = vim.env.SESSION_TEST_REPORT
local expect_cwd = vim.env.SESSION_TEST_CWD or ""
local out = {}

local function say(ok, name, detail)
  local line = (ok and "PASS: " or "FAIL: ") .. name
  if detail and detail ~= "" then
    line = line .. " (" .. detail .. ")"
  end
  out[#out + 1] = line
end

local function base(buf)
  local name = vim.api.nvim_buf_get_name(buf)
  if name == "" then
    return ""
  end
  return vim.fn.fnamemodify(name, ":t")
end

local function listed(wanted)
  for _, buf in ipairs(vim.api.nvim_list_bufs()) do
    if vim.bo[buf].buflisted and base(buf) == wanted then
      return true
    end
  end
  return false
end

local function each_win()
  local rows = {}
  for _, win in ipairs(vim.api.nvim_list_wins()) do
    local buf = vim.api.nvim_win_get_buf(win)
    rows[#rows + 1] = {
      float = vim.api.nvim_win_get_config(win).relative ~= "",
      bt = vim.bo[buf].buftype,
      ft = vim.bo[buf].filetype,
      base = base(buf),
      line = vim.api.nvim_win_get_cursor(win)[1],
      winbar = vim.wo[win].winbar,
      buf = buf,
    }
  end
  return rows
end

local function treesitter_on(buf)
  local indent = vim.bo[buf].indentexpr or ""
  if indent:find("treesitter", 1, true) then
    return true
  end
  local ok, hl = pcall(function()
    return vim.treesitter.highlighter.active[buf]
  end)
  return ok and hl ~= nil
end

local function lsp_names(buf)
  local names = {}
  local ok, clients = pcall(vim.lsp.get_clients, { bufnr = buf })
  if ok then
    for _, client in ipairs(clients) do
      names[#names + 1] = client.name
    end
  end
  return table.concat(names, ",")
end

local function finish()
  local msgs = ""
  pcall(function()
    msgs = vim.api.nvim_exec2("messages", { output = true }).output or ""
  end)
  if msgs ~= "" then
    out[#out + 1] = "MESSAGES:"
    for line in msgs:gmatch("[^\n]+") do
      out[#out + 1] = "  " .. line
    end
  end
  vim.fn.writefile(out, report_path)
  vim.o.confirm = false
  for _, buf in ipairs(vim.api.nvim_list_bufs()) do
    if vim.api.nvim_buf_is_valid(buf) and vim.bo[buf].buftype == "terminal" then
      local job = vim.b[buf].terminal_job_id
      if job then
        pcall(vim.fn.jobstop, job)
      end
      pcall(function()
        vim.bo[buf].modified = false
      end)
    end
  end
  pcall(function()
    vim.lsp.stop_client(vim.lsp.get_clients())
  end)
  -- :qa is what a person does. qa! is only the fallback so a stopped job
  -- cannot sit forever at a prompt in headless Neovim.
  if not pcall(vim.cmd, "qa") then
    vim.cmd("qa!")
  end
end

local function layout(tag, kind)
  local files, trees, terms, blanks = {}, 0, 0, 0
  local bad = {}
  for _, win in ipairs(each_win()) do
    if win.float then
      bad[#bad + 1] = "float:" .. win.ft
    elseif win.ft == "NvimTree" then
      trees = trees + 1
      say(win.winbar == "", tag .. " nvim-tree has no winbar", win.winbar)
    elseif win.bt == "terminal" then
      terms = terms + 1
    elseif win.bt ~= "" or win.base == "" then
      blanks = blanks + 1
      bad[#bad + 1] = (win.bt == "" and "blank" or win.bt) .. "/" .. win.ft
    else
      files[#files + 1] = win
    end
  end
  local by = {}
  for _, win in ipairs(files) do
    by[win.base] = win
  end
  if kind == "setup" then
    say(terms >= 1, tag .. " terminal is open", tostring(terms))
    say(trees >= 1, tag .. " nvim-tree is open", tostring(trees))
    say(listed("c.txt"), tag .. " c.txt is listed")
    say(by["a.lua"] ~= nil and by["a.lua"].line == 3, tag .. " cursor on line 3 of a.lua before quit", tostring(by["a.lua"] and by["a.lua"].line or "missing"))
  elseif kind == "restored" then
    say(#files == 2, tag .. " exactly 2 file windows", tostring(#files))
    say(trees == 1, tag .. " nvim-tree window", tostring(trees))
    say(terms == 0, tag .. " no terminal windows", tostring(terms))
    say(blanks == 0 and #bad == 0, tag .. " no blank or extra windows", table.concat(bad, ","))
    say(by["a.lua"] ~= nil, tag .. " window a.lua")
    say(by["b.py"] ~= nil, tag .. " window b.py")
    if by["a.lua"] then
      say(by["a.lua"].ft == "lua", tag .. " a.lua filetype is lua", by["a.lua"].ft)
      say(by["a.lua"].line == 3, tag .. " a.lua cursor line 3", tostring(by["a.lua"].line))
      say(treesitter_on(by["a.lua"].buf), tag .. " a.lua treesitter started")
      local lsp = lsp_names(by["a.lua"].buf)
      say(lsp:find("lua_ls", 1, true) ~= nil, tag .. " a.lua LSP attached", lsp)
    end
    if by["b.py"] then
      say(by["b.py"].ft == "python", tag .. " b.py filetype is python", by["b.py"].ft)
      say(treesitter_on(by["b.py"].buf), tag .. " b.py treesitter started")
    end
    say(base(vim.api.nvim_get_current_buf()) == "a.lua", tag .. " current window is a.lua", base(vim.api.nvim_get_current_buf()))
    say(vim.api.nvim_win_get_cursor(0)[1] == 3, tag .. " current cursor line 3", tostring(vim.api.nvim_win_get_cursor(0)[1]))
    say(listed("c.txt"), tag .. " c.txt is a listed buffer")
    say(by["c.txt"] == nil, tag .. " c.txt is not a window")
    local cwd = vim.uv.fs_realpath(vim.fn.getcwd()) or vim.fn.getcwd()
    local want = vim.uv.fs_realpath(expect_cwd) or expect_cwd
    say(cwd == want, tag .. " cwd is the project", cwd)
  elseif kind == "file" then
    local names = {}
    for _, win in ipairs(files) do
      names[#names + 1] = win.base
    end
    say(by["b.py"] == nil, tag .. " did not restore b.py", table.concat(names, ","))
    say(by["a.lua"] ~= nil, tag .. " opened the file argument")
    say(not listed("c.txt"), tag .. " did not restore c.txt")
    say(terms == 0, tag .. " did not restore a terminal", tostring(terms))
    say(trees == 1, tag .. " explorer still opened", tostring(trees))
  elseif kind == "empty" then
    say(not listed("a.lua") and not listed("b.py") and not listed("c.txt"), tag .. " no restored file buffers")
    say(#files == 0, tag .. " no restored file windows", tostring(#files))
    say(terms == 0, tag .. " no terminal", tostring(terms))
    say(trees == 1, tag .. " explorer opens on an empty start", tostring(trees))
    say(blanks == 1, tag .. " one empty editor window", tostring(blanks))
  end
end

local function later(fn)
  vim.api.nvim_create_autocmd("VimEnter", {
    callback = function()
      -- Explorer restores on one turn and opens the tree on the next
      -- (nvim-tree closes trees from SessionLoadPost in between).
      -- This extra schedule runs after that open.
      vim.schedule(function()
        vim.schedule(function()
          local ok, err = xpcall(fn, debug.traceback)
          if not ok then
            out[#out + 1] = "FAIL: driver crashed (" .. tostring(err):gsub("%s+", " ") .. ")"
          end
          finish()
        end)
      end)
    end,
  })
end

local function focus_a()
  for _, win in ipairs(vim.api.nvim_list_wins()) do
    if base(vim.api.nvim_win_get_buf(win)) == "a.lua" then
      vim.api.nvim_set_current_win(win)
      vim.api.nvim_win_set_cursor(win, { 3, 0 })
    end
  end
end

if mode == "setup" then
  later(function()
    vim.cmd("edit a.lua")
    vim.cmd("vsplit b.py")
    vim.cmd("badd c.txt")
    focus_a()
    vim.cmd("botright new")
    -- :terminal starts a shell. This sandbox blocks that (E903). A terminal
    -- buffer from nvim_open_term is the same buftype the saver must drop.
    local how = "terminal"
    local ok_term, err_term = pcall(vim.cmd, "terminal")
    if not ok_term then
      how = "nvim_open_term"
      ok_term, err_term = pcall(vim.api.nvim_open_term, vim.api.nvim_get_current_buf(), {})
    end
    local detail = ok_term and how or tostring(err_term):match("^[^\n]*")
    say(ok_term, "opened a terminal split", detail)
    focus_a()
    layout("setup", "setup")
  end)
elseif mode == "check" then
  later(function()
    vim.wait(8000, function()
      for _, buf in ipairs(vim.api.nvim_list_bufs()) do
        if base(buf) == "a.lua" then
          local ok, clients = pcall(vim.lsp.get_clients, { bufnr = buf })
          if ok and #clients > 0 then
            return true
          end
        end
      end
      return false
    end, 100)
    layout("restore", "restored")
  end)
elseif mode == "file" then
  later(function()
    layout("file arg", "file")
  end)
elseif mode == "forget" then
  later(function()
    vim.cmd("SessionForget")
    say(true, "ran SessionForget")
  end)
elseif mode == "empty" then
  later(function()
    layout("after forget", "empty")
  end)
else
  later(function()
    say(false, "unknown SESSION_TEST_MODE", mode)
  end)
end
LUA

# run_nvim <name> <cwd> <mode> [extra nvim args...]
# Extra args are file/dir arguments. The driver is a -c command, so it does
# not count as opening a file and does not change session mode.
run_nvim() {
  local name="$1" cwd="$2" mode="$3"
  shift 3
  local log="$TMP/$name.log" report="$TMP/$name.report"
  : >"$report"
  (
    cd "$cwd" || exit 99
    export XDG_STATE_HOME="$STATE"
    export SESSION_TEST_MODE="$mode"
    export SESSION_TEST_REPORT="$report"
    export SESSION_TEST_CWD="$PROJ"
    nvim -i NONE --headless "$@" -c "luafile $DRIVE"
  ) >"$log" 2>&1 &
  local pid=$!
  NVIM_PIDS="$NVIM_PIDS $pid"
  local i=0
  while kill -0 "$pid" 2>/dev/null; do
    i=$((i + 1))
    if [ "$i" -gt 120 ]; then
      kill "$pid" 2>/dev/null || true
      wait "$pid" 2>/dev/null || true
      fail "$name timed out after 120s"
      echo "---- $name log ----"
      cat "$log"
      return 1
    fi
    sleep 1
  done
  wait "$pid" || true
  if [ ! -s "$report" ]; then
    fail "$name produced no report"
    echo "---- $name log ----"
    cat "$log"
    return 1
  fi
  local line
  while IFS= read -r line; do
    case "$line" in
      PASS:*) pass "${line#PASS: }" ;;
      FAIL:*) fail "${line#FAIL: }" ;;
      *) printf '%s\n' "$line" ;;
    esac
  done <"$report"
  if grep -E -q 'Error detected|stack traceback|^E[0-9]+:' "$log"; then
    echo "---- $name log ----"
    cat "$log"
  fi
}

session_file() {
  find "$STATE/nvim/sessions" -type f -name '*.vim' 2>/dev/null | sort
}

echo "== a. save a layout with a tree and a terminal =="
run_nvim setup "$PROJ" setup
# bash 3.2 (macOS /bin/bash) has no mapfile.
SESS=""
SESS_N=0
while IFS= read -r line; do
  if [ -n "$line" ]; then
    SESS_N=$((SESS_N + 1))
    SESS="$line"
  fi
done < <(session_file)
if [ "$SESS_N" -eq 1 ] && [ -s "$SESS" ]; then
  pass "one session file was written"
  if grep -q 'a\.lua' "$SESS" && grep -q 'b\.py' "$SESS" && grep -q 'c\.txt' "$SESS"; then
    pass "session records a.lua, b.py, and c.txt"
  else
    fail "session is missing one of the three files"
  fi
  if grep -E -q 'term://|NvimTree|toggleterm|snacks_terminal|claudecode' "$SESS"; then
    fail "session contains a tool window"
  else
    pass "session has no tree or terminal"
  fi
else
  fail "expected one session file, found $SESS_N"
  SESS=""
fi

echo "== b. nvim with no args restores that folder =="
run_nvim restore "$PROJ" check

echo "== c. nvim <dir> from another cwd restores the same folder =="
run_nvim restore-dir "$OTHER" check "$PROJ"

echo "== d. nvim <dir>/a.lua does not restore or touch the session =="
if [ -n "$SESS" ]; then
  cp "$SESS" "$TMP/before.vim"
  BEFORE_M=$(stat -f '%m' "$SESS")
  BEFORE_N=$(session_file | wc -l | tr -d ' ')
  run_nvim file-arg "$OTHER" file "$PROJ/a.lua"
  AFTER_M=$(stat -f '%m' "$SESS")
  AFTER_N=$(session_file | wc -l | tr -d ' ')
  if cmp -s "$TMP/before.vim" "$SESS" && [ "$BEFORE_M" = "$AFTER_M" ]; then
    pass "file argument left the session file unchanged"
  else
    fail "file argument changed the session file (mtime $BEFORE_M -> $AFTER_M)"
  fi
  if [ "$BEFORE_N" = "$AFTER_N" ]; then
    pass "file argument did not add a session file"
  else
    fail "session file count changed ($BEFORE_N -> $AFTER_N)"
  fi
else
  fail "skipped the file-argument check because no session was saved"
fi

echo "== e. SessionForget deletes the session; the next start is empty =="
run_nvim forget "$PROJ" forget
LEFT=$(session_file | wc -l | tr -d ' ')
if [ "$LEFT" -eq 0 ]; then
  pass "session file is gone after SessionForget"
else
  fail "session file still exists after SessionForget ($LEFT)"
fi
run_nvim empty "$PROJ" empty

echo
if [ "$FAILS" -eq 0 ]; then
  echo "All checks passed."
  exit 0
fi
echo "$FAILS check(s) failed."
exit 1
