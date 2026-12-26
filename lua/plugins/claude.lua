-- Claude Code in a side panel, like the Claude extension in VS Code.
-- It runs the `claude` CLI (your normal Claude login) and sees your open file
-- and selection. Proposed edits open as a diff you accept or reject.
return {
  "coder/claudecode.nvim",
  dependencies = { "folke/snacks.nvim" },
  cmd = { "ClaudeCode", "ClaudeCodeFocus", "ClaudeCodeSend", "ClaudeCodeAdd" },
  init = function()
    -- Mouse wheel over the Claude panel scrolls Claude's conversation, even
    -- when the panel isn't focused. Without this, Neovim scrolls the terminal
    -- buffer itself and the whole screen (input box included) moves.
    -- We send the wheel to Claude as a terminal mouse event (SGR encoding).
    local function wheel(key, button)
      return function()
        local pos = vim.fn.getmousepos()
        local win = pos.winid
        local buf = win ~= 0 and vim.api.nvim_win_get_buf(win) or nil
        local chan = buf and vim.bo[buf].buftype == "terminal" and vim.bo[buf].filetype == "claudecode"
          and vim.bo[buf].channel
        if chan and chan > 0 and pos.winrow > 0 then
          vim.api.nvim_chan_send(chan, string.format("\27[<%d;%d;%dM", button, math.max(pos.wincol, 1), pos.winrow))
        else
          vim.api.nvim_feedkeys(vim.keycode(key), "n", false)
        end
      end
    end
    for _, mode in ipairs({ "n", "i", "x" }) do
      vim.keymap.set(mode, "<ScrollWheelUp>", wheel("<ScrollWheelUp>", 64), { desc = "Scroll" })
      vim.keymap.set(mode, "<ScrollWheelDown>", wheel("<ScrollWheelDown>", 65), { desc = "Scroll" })
    end
  end,
  config = function(_, opts)
    require("claudecode").setup(opts)
    -- Opening or closing another split (the Run console) resizes the Claude
    -- panel, and its fullscreen UI is left half-drawn. Once the layout has
    -- settled, send Ctrl-L so Claude repaints itself.
    local timer = assert(vim.uv.new_timer())
    vim.api.nvim_create_autocmd("WinResized", {
      group = vim.api.nvim_create_augroup("claude_repaint", { clear = true }),
      callback = function()
        local resized = vim.v.event.windows or {}
        timer:stop()
        timer:start(150, 0, vim.schedule_wrap(function()
          for _, win in ipairs(resized) do
            if vim.api.nvim_win_is_valid(win) then
              local buf = vim.api.nvim_win_get_buf(win)
              if vim.bo[buf].buftype == "terminal" and vim.bo[buf].filetype == "claudecode" then
                local chan = vim.bo[buf].channel
                if chan and chan > 0 then
                  pcall(vim.api.nvim_chan_send, chan, "\12")
                end
              end
            end
          end
        end))
      end,
    })
  end,
  opts = {
    -- Fullscreen mode: the input box stays fixed at the bottom and the
    -- wheel scrolls only the conversation (Claude Code's /tui fullscreen).
    env = { CLAUDE_CODE_NO_FLICKER = "1" },
    terminal = {
      -- Keep Claude inside Neovim. "auto" would open a separate Ghostty pane.
      provider = "snacks",
      split_side = "right",
      split_width_percentage = 0.35,
    },
  },
  keys = {
    { "<leader>a", nil, desc = "AI (Claude)" },
    { "<leader>ac", "<cmd>ClaudeCode<cr>", desc = "Toggle Claude panel" },
    { "<leader>af", "<cmd>ClaudeCodeFocus<cr>", desc = "Focus Claude panel" },
    { "<leader>ar", "<cmd>ClaudeCode --resume<cr>", desc = "Resume a past chat" },
    { "<leader>aC", "<cmd>ClaudeCode --continue<cr>", desc = "Continue last chat" },
    { "<leader>ab", "<cmd>ClaudeCodeAdd %<cr>", desc = "Add current file to chat" },
    { "<leader>as", "<cmd>ClaudeCodeSend<cr>", mode = "x", desc = "Send selection to Claude" },
    { "<leader>as", "<cmd>ClaudeCodeTreeAdd<cr>", ft = "NvimTree", desc = "Add file to chat" },
    { "<leader>aa", "<cmd>ClaudeCodeDiffAccept<cr>", desc = "Accept Claude's change" },
    { "<leader>ad", "<cmd>ClaudeCodeDiffDeny<cr>", desc = "Reject Claude's change" },
    -- Cmd+Esc, as in VS Code: open/focus the panel, or hide it when focused.
    { "<D-Esc>", "<cmd>ClaudeCodeFocus<cr>", mode = { "n", "i", "x", "t" }, desc = "Toggle Claude panel" },
  },
}
