local group = vim.api.nvim_create_augroup("user_config", { clear = true })

-- Before plugin hooks: a file that lands in a panel is moved to the editor
-- while the command that opened it is still running.
require("config.editor_window").setup()

-- Treesitter fold arrows. After editor_window so a panel window is classified
-- the same way when a buffer first shows up.
require("config.folds").setup()

-- Brief flash on yank, same idea as VS Code's "copied" cue.
vim.api.nvim_create_autocmd("TextYankPost", {
  group = group,
  callback = function()
    vim.hl.on_yank({ timeout = 150 })
  end,
})

-- Inline diagnostics: text in the buffer, a sign, and an underline.
vim.diagnostic.config({
  virtual_text = { spacing = 2, prefix = "●" },
  signs = {
    text = vim.g.have_nerd_font and {
      [vim.diagnostic.severity.ERROR] = "",
      [vim.diagnostic.severity.WARN] = "",
      [vim.diagnostic.severity.INFO] = "",
      [vim.diagnostic.severity.HINT] = "",
    } or {
      [vim.diagnostic.severity.ERROR] = "E",
      [vim.diagnostic.severity.WARN] = "W",
      [vim.diagnostic.severity.INFO] = "I",
      [vim.diagnostic.severity.HINT] = "H",
    },
  },
  underline = true,
  update_in_insert = false,
  severity_sort = true,
  float = { border = "rounded", source = true },
})

-- ▶ Run in the top-right of files we can run (lua/config/runner.lua).
require("config.runner").setup()

-- Closing a file goes to the previously opened one, not the explorer.
require("config.close").setup()

-- Named files save themselves, and a clean buffer picks up edits from disk.
require("config.autosave").setup()

-- Ruff is the linter/formatter; basedpyright owns hover so the two don't fight.
vim.api.nvim_create_autocmd("LspAttach", {
  group = group,
  callback = function(args)
    local client = vim.lsp.get_client_by_id(args.data.client_id)
    if client and client.name == "ruff" then
      client.server_capabilities.hoverProvider = false
    end
  end,
})

-- Terminal windows (Claude panel, Run console, shell) take keys only in
-- terminal mode. Enter it whenever one gets focus, by click or window switch.
-- <C-\><C-n> still leaves it, and stays out until you focus the window again.
vim.api.nvim_create_autocmd({ "WinEnter", "BufEnter", "TermOpen" }, {
  group = vim.api.nvim_create_augroup("terminal_auto_insert", { clear = true }),
  callback = function(ev)
    if vim.bo[ev.buf].buftype ~= "terminal" then
      return
    end
    vim.schedule(function()
      if vim.api.nvim_get_current_buf() == ev.buf and vim.api.nvim_get_mode().mode == "n" then
        vim.cmd.startinsert()
      end
    end)
  end,
})
