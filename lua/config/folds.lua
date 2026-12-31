-- Treesitter folds with a one-cell arrow just left of the code: "v" on the
-- line a block starts, ">" when that block is collapsed. Same plain glyphs
-- as the explorer. The arrow is Neovim's fold column; the rest of the gutter
-- still toggles breakpoints (lua/config/breakpoint_click.lua).

local M = {}

local ns = vim.api.nvim_create_namespace("fold_arrows")
-- Ephemeral inline text is only drawn when the buffer already has some
-- permanent inline virtual text. One empty mark per buffer does that.
local primer_ns = vim.api.nvim_create_namespace("fold_arrows_primer")
local refreshing = {}
-- Closed folds for a window+buffer, taken on leave. Coming back from a
-- panel recomputes expr folds open; this puts the closed ones back.
local closed_at_leave = {}

local function has_query(buf)
  local ft = vim.bo[buf].filetype
  if ft == "" or vim.bo[buf].buftype ~= "" then
    return false
  end
  local lang = vim.treesitter.language.get_lang(ft)
  if not lang or lang == "" then
    return false
  end
  local ok, query = pcall(vim.treesitter.query.get, lang, "folds")
  return ok and query ~= nil
end

local function eligible(win, buf)
  if vim.api.nvim_win_get_config(win).relative ~= "" or vim.wo[win].diff or vim.wo[win].previewwindow then
    return false
  end
  if require("config.editor_window").is_side_panel(buf) then
    return false
  end
  return has_query(buf)
end

-- Levels are cached asynchronously. zx before the cache exists records "no
-- folds" and nothing asks again, so a big file would never grow arrows.
local function sample_open(win)
  return vim.api.nvim_win_call(win, function()
    local last = vim.api.nvim_buf_line_count(0)
    local step = math.max(1, math.floor(last / 40))
    for lnum = 1, last, step do
      if vim.fn.foldlevel(lnum) > 0 then
        return true
      end
    end
    return false
  end)
end

local function cache_has_fold(buf)
  return vim.api.nvim_buf_call(buf, function()
    local last = vim.api.nvim_buf_line_count(buf)
    local step = math.max(1, math.floor(last / 40))
    for lnum = 1, last, step do
      local ok, level = pcall(vim.treesitter.foldexpr, lnum)
      if ok and type(level) == "string" and level ~= "0" and level ~= "" then
        return true
      end
    end
    return false
  end)
end

local function recompute(win)
  vim.api.nvim_win_call(win, function()
    pcall(vim.cmd, "silent! normal! zx")
  end)
end

local function arm_refresh(win, buf)
  if vim.b[buf].ts_fold_ready or refreshing[buf] then
    return
  end
  refreshing[buf] = true
  local tries = 0
  local function tick()
    tries = tries + 1
    if not vim.api.nvim_buf_is_valid(buf) or vim.b[buf].ts_fold_ready then
      refreshing[buf] = nil
      return
    end
    local alive = vim.api.nvim_win_is_valid(win) and vim.api.nvim_win_get_buf(win) == buf
    local target = alive and win or vim.fn.win_findbuf(buf)[1]
    if target and vim.wo[target].foldmethod == "expr" then
      if sample_open(target) then
        vim.b[buf].ts_fold_ready = true
        refreshing[buf] = nil
        return
      end
      if cache_has_fold(buf) or tries >= 8 then
        recompute(target)
        vim.b[buf].ts_fold_ready = true
        refreshing[buf] = nil
        return
      end
    elseif tries >= 8 then
      refreshing[buf] = nil
      return
    end
    vim.defer_fn(tick, 40 * tries)
  end
  vim.defer_fn(tick, 30)
end

-- Session lines after :edit close folds by line number. That is a no-op
-- until the treesitter cache has a level, so wait here, inside the edit,
-- while g:SessionLoad is still set.
local function sync_folds(win, buf)
  pcall(vim.api.nvim_buf_call, buf, function()
    vim.treesitter.foldexpr(1)
  end)
  vim.wait(1000, function()
    return not vim.api.nvim_buf_is_valid(buf) or cache_has_fold(buf)
  end, 20)
  if vim.api.nvim_win_is_valid(win) then
    recompute(win)
  end
  if vim.api.nvim_buf_is_valid(buf) then
    vim.b[buf].ts_fold_ready = true
  end
end

local function arrow_fillchars(win)
  vim.api.nvim_win_call(win, function()
    -- A local fillchars value replaces the global one item by item, so a
    -- window that only has "eob" falls back to the default "-" arrow.
    local cur = vim.opt_local.fillchars:get()
    cur.eob = cur.eob or " "
    cur.fold = " "
    cur.foldopen = "v"
    cur.foldclose = ">"
    cur.foldsep = " "
    cur.foldinner = " "
    vim.opt_local.fillchars = cur
  end)
end

local function prime(buf)
  -- Kept off the first line. An empty mark anywhere is enough for the
  -- drawer to honour the per-window fold counts.
  if #vim.api.nvim_buf_get_extmarks(buf, primer_ns, 0, -1, { limit = 1 }) > 0 then
    return
  end
  local last = math.max(vim.api.nvim_buf_line_count(buf), 1)
  local line = vim.api.nvim_buf_get_lines(buf, last - 1, last, false)[1] or ""
  pcall(vim.api.nvim_buf_set_extmark, buf, primer_ns, last - 1, #line, {
    virt_text = { { "", "NonText" } },
    virt_text_pos = "inline",
    priority = 1,
  })
end

local function enable(win, buf)
  local wo = vim.wo[win]
  local already = wo.foldmethod == "expr" and (wo.foldexpr or ""):find("treesitter.foldexpr", 1, true)
  -- 99 first: foldlevel 0 would close every block the moment expr turns on.
  -- A session sets the saved level after this returns. Reassigning foldmethod
  -- on a window that already has it throws away blocks closed by hand.
  if not already and (not vim.b[buf].ts_fold_init or vim.g.SessionLoad == 1) then
    wo.foldlevel = 99
    vim.b[buf].ts_fold_init = true
  end
  if not already then
    wo.foldmethod = "expr"
    wo.foldexpr = "v:lua.vim.treesitter.foldexpr()"
  end
  if wo.foldtext ~= "" then
    wo.foldtext = ""
  end
  if not wo.foldenable then
    wo.foldenable = true
  end
  if wo.foldcolumn ~= "1" then
    wo.foldcolumn = "1"
  end
  if wo.statuscolumn ~= "%s%l%C" then
    wo.statuscolumn = "%s%l%C"
  end
  vim.w[win].fold_arrows = true
  prime(buf)
  arrow_fillchars(win)
  if not already then
    if vim.g.SessionLoad == 1 then
      sync_folds(win, buf)
    else
      arm_refresh(win, buf)
    end
  end
  local ranges = closed_at_leave[buf]
  if ranges and #ranges > 0 then
    -- One shot. A later WinEnter must not close blocks the user has opened.
    closed_at_leave[buf] = nil
    vim.schedule(function()
      local target = win
      if not (vim.api.nvim_win_is_valid(target) and vim.api.nvim_win_get_buf(target) == buf) then
        target = vim.api.nvim_buf_is_valid(buf) and vim.fn.win_findbuf(buf)[1] or nil
      end
      if not target then
        closed_at_leave[buf] = ranges
        return
      end
      vim.api.nvim_win_call(target, function()
        local view = vim.fn.winsaveview()
        for _, range in ipairs(ranges) do
          local lnum, text = range[1], range[2]
          if vim.fn.getline(lnum) == text and vim.fn.foldlevel(lnum) > 0 and vim.fn.foldclosed(lnum) ~= lnum then
            pcall(vim.cmd, "keepjumps " .. lnum .. "foldclose")
          end
        end
        vim.fn.winrestview(view)
      end)
    end)
  end
end

local function snapshot(win, buf)
  if vim.wo[win].foldmethod ~= "expr" then
    return
  end
  local ranges = {}
  vim.api.nvim_win_call(win, function()
    local line = 1
    local last = vim.api.nvim_buf_line_count(buf)
    while line <= last do
      local start = vim.fn.foldclosed(line)
      if start >= line then
        ranges[#ranges + 1] = { start, vim.fn.getline(start) }
        line = vim.fn.foldclosedend(line) + 1
      else
        line = line + 1
      end
    end
  end)
  -- Keyed by buffer. The file may come back in a different window: a panel
  -- window does not keep it (see editor_window.lua).
  closed_at_leave[buf] = ranges
end

local function disable(win)
  vim.w[win].fold_arrows = nil
  local wo = vim.wo[win]
  if wo.foldcolumn ~= "0" then
    wo.foldcolumn = "0"
  end
  if wo.statuscolumn ~= "" then
    wo.statuscolumn = ""
  end
  -- A text file or a panel has no treesitter folds. Drop the expr method so
  -- za does not act on a stale lua expression. The file's own closed blocks
  -- were snapshotted on BufWinLeave, before this runs.
  local buf = vim.api.nvim_win_get_buf(win)
  if not wo.diff and not has_query(buf) and (wo.foldexpr or ""):find("treesitter.foldexpr", 1, true) then
    wo.foldmethod = "manual"
    wo.foldexpr = "0"
    wo.foldtext = "foldtext()"
  elseif wo.diff then
    vim.api.nvim_win_call(win, function()
      vim.opt_local.fillchars:append({ fold = "·" })
    end)
  end
end

local function apply(win)
  if not vim.api.nvim_win_is_valid(win) or vim.api.nvim_win_get_config(win).relative ~= "" then
    return
  end
  local buf = vim.api.nvim_win_get_buf(win)
  if eligible(win, buf) then
    enable(win, buf)
    return
  end
  -- The flag is cleared once. A later buffer swap can leave the column
  -- behind, so also notice our own expression and statuscolumn.
  local wo = vim.wo[win]
  if vim.w[win].fold_arrows
    or wo.statuscolumn == "%s%l%C"
    or ((wo.foldexpr or ""):find("treesitter.foldexpr", 1, true) and wo.foldcolumn ~= "0")
  then
    disable(win)
  end
end

function M.in_arrow_column(win, pos, info)
  if vim.w[win].fold_arrows ~= true then
    return false
  end
  local width = tonumber(vim.wo[win].foldcolumn) or 0
  if width <= 0 then
    return false
  end
  info = info or vim.fn.getwininfo(win)[1]
  if not info then
    return false
  end
  return pos.wincol > info.textoff - width and pos.wincol <= info.textoff
end

function M.toggle(win, line, glyph)
  if not vim.api.nvim_win_is_valid(win) then
    return
  end
  vim.api.nvim_win_call(win, function()
    local view = vim.fn.winsaveview()
    local cmd = glyph == ">" and "foldopen" or "foldclose"
    pcall(vim.cmd, "keepjumps " .. line .. cmd)
    vim.fn.winrestview(view)
  end)
end

-- True when the click is on the arrow column. A blank cell consumes the
-- click too: it is not a breakpoint, and it does not move the cursor.
function M.click()
  local pos = vim.fn.getmousepos()
  local win = pos.winid
  if win == 0 or pos.line == 0 or not vim.api.nvim_win_is_valid(win) then
    return false
  end
  if not M.in_arrow_column(win, pos) then
    return false
  end
  local glyph = vim.fn.screenstring(pos.screenrow, pos.screencol)
  if glyph == "v" or glyph == ">" then
    local line = pos.line
    vim.schedule(function()
      M.toggle(win, line, glyph)
    end)
  end
  return true
end

function M.setup()
  -- Global too: a new window copies this before its own local value exists.
  -- "fold" stays at the default dot so diff fillers are unchanged.
  vim.opt.fillchars:append({
    foldopen = "v",
    foldclose = ">",
    foldsep = " ",
    foldinner = " ",
  })
  vim.api.nvim_set_decoration_provider(ns, {
    -- Extmarks have to exist before the line is drawn. on_line is too late
    -- for a closed fold, so the count is attached up here.
    on_win = function(_, win, buf, top, bot)
      if vim.w[win].fold_arrows ~= true then
        return false
      end
      -- Reading the buffer through the API is rejected while drawing
      -- (textlock). getbufline is not, and an error here disables the provider.
      local ok, err = pcall(function()
        -- Counts are buffer marks. Drop the previous window's before drawing
        -- this one, or an open split shows the other split's "... N lines".
        vim.api.nvim_buf_clear_namespace(buf, ns, top, bot + 1)
        -- foldclosed follows the current window. Ask this window once.
        local closed = vim.api.nvim_win_call(win, function()
          local found = {}
          local last = vim.fn.line("$")
          for lnum = top + 1, bot + 1 do
            if lnum < 1 or lnum > last then
              break
            end
            if vim.fn.foldclosed(lnum) == lnum then
              found[#found + 1] = { lnum, vim.fn.foldclosedend(lnum) - lnum + 1, vim.fn.getline(lnum) }
            end
          end
          return found
        end)
        for _, item in ipairs(closed) do
          local lnum, n, text = item[1], item[2], item[3]
          vim.api.nvim_buf_set_extmark(buf, ns, lnum - 1, #text, {
            virt_text = { { " ... " .. n .. " lines", "Comment" } },
            virt_text_pos = "inline",
            ephemeral = true,
          })
        end
      end)
      if not ok then
        vim.schedule(function()
          vim.notify_once("Fold arrows: " .. tostring(err), vim.log.levels.WARN)
        end)
      end
    end,
  })

  local group = vim.api.nvim_create_augroup("fold_arrows", { clear = true })
  local function apply_event(ev)
    local win = ev.win
    if not win or win == 0 or not vim.api.nvim_win_is_valid(win) then
      win = vim.api.nvim_get_current_win()
    end
    if vim.api.nvim_win_is_valid(win) and vim.api.nvim_win_get_buf(win) == ev.buf then
      apply(win)
    end
  end
  vim.api.nvim_create_autocmd({ "BufWinEnter", "FileType" }, {
    group = group,
    callback = apply_event,
  })
  vim.api.nvim_create_autocmd({ "WinEnter", "VimEnter" }, {
    group = group,
    callback = function()
      for _, win in ipairs(vim.api.nvim_list_wins()) do
        apply(win)
      end
    end,
  })
  vim.api.nvim_create_autocmd("OptionSet", {
    group = group,
    pattern = "diff",
    callback = function()
      apply(vim.api.nvim_get_current_win())
    end,
  })
  -- An old session file sets foldmethod=manual and foldlevel=0 after the
  -- edit. Put treesitter folds back, open. A session saved with these folds
  -- already has foldmethod=expr, so its closed blocks are left alone.
  vim.api.nvim_create_autocmd("SessionLoadPost", {
    group = group,
    callback = function()
      for _, win in ipairs(vim.api.nvim_list_wins()) do
        if vim.api.nvim_win_is_valid(win) then
          local kept = vim.wo[win].foldmethod == "expr"
            and (vim.wo[win].foldexpr or ""):find("treesitter.foldexpr", 1, true)
          apply(win)
          if vim.w[win].fold_arrows and not kept then
            vim.wo[win].foldlevel = 99
            vim.b[vim.api.nvim_win_get_buf(win)].ts_fold_init = true
          end
        end
      end
    end,
  })
  vim.api.nvim_create_autocmd("BufWinLeave", {
    group = group,
    callback = function(ev)
      -- Not always the current window: a click can replace a buffer behind
      -- the one that has focus.
      local wins = vim.fn.win_findbuf(ev.buf)
      if ev.win and ev.win ~= 0 and vim.api.nvim_win_is_valid(ev.win) then
        wins[#wins + 1] = ev.win
      end
      for _, win in ipairs(wins) do
        if vim.api.nvim_win_is_valid(win) and vim.api.nvim_win_get_buf(win) == ev.buf then
          snapshot(win, ev.buf)
          return
        end
      end
    end,
  })
  vim.api.nvim_create_autocmd("BufWipeout", {
    group = group,
    callback = function(ev)
      refreshing[ev.buf] = nil
    end,
  })
end

return M
