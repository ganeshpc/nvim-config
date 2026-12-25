-- Claude Code in a side panel, like the Claude extension in VS Code.
-- It runs the `claude` CLI (your normal Claude login) and sees your open file
-- and selection. Proposed edits open as a diff you accept or reject.
return {
  "coder/claudecode.nvim",
  dependencies = { "folke/snacks.nvim" },
  cmd = { "ClaudeCode", "ClaudeCodeFocus", "ClaudeCodeSend", "ClaudeCodeAdd" },
  opts = {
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
