local group = vim.api.nvim_create_augroup("user_config", { clear = true })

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
    text = {
      [vim.diagnostic.severity.ERROR] = "",
      [vim.diagnostic.severity.WARN] = "",
      [vim.diagnostic.severity.INFO] = "",
      [vim.diagnostic.severity.HINT] = "",
    },
  },
  underline = true,
  update_in_insert = false,
  severity_sort = true,
  float = { border = "rounded", source = true },
})

-- ▶ Run in the top-right of files we can run (lua/config/runner.lua).
require("config.runner").setup()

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
