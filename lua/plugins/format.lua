-- Format on save. A missing formatter is skipped (no error). <leader>uf toggles it.
-- Java has no external formatter: conform asks jdtls (lsp_format = "prefer").
return {
  "stevearc/conform.nvim",
  event = { "BufWritePre" },
  cmd = { "ConformInfo" },
  dependencies = { "mason-org/mason.nvim" },
  config = function()
    local prettier = { "prettierd", "prettier", stop_after_first = true, lsp_format = "fallback" }
    require("conform").setup({
      notify_on_error = false,
      notify_no_formatters = false,
      default_format_opts = { lsp_format = "fallback", timeout_ms = 10000, quiet = true },
      formatters_by_ft = {
        javascript = prettier,
        javascriptreact = prettier,
        typescript = prettier,
        typescriptreact = prettier,
        json = prettier,
        jsonc = prettier,
        css = prettier,
        html = prettier,
        markdown = prettier,
        python = { "ruff_organize_imports", "ruff_format", lsp_format = "fallback" },
        java = { lsp_format = "prefer" },
        lua = { "stylua", lsp_format = "fallback" },
      },
      format_on_save = function(bufnr)
        if vim.g.format_on_save == false or vim.b[bufnr].format_on_save == false then
          return nil
        end
        return { timeout_ms = 10000, lsp_format = "fallback", quiet = true }
      end,
    })
  end,
}
