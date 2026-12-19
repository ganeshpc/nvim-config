-- Language servers via mason + Neovim's vim.lsp.config / vim.lsp.enable.
-- Java is started by nvim-jdtls (lua/plugins/java.lua), not vim.lsp.enable.
-- Install that server with :JdtlsInstall. Mason's jdtls package URL 404s.
return {
  "neovim/nvim-lspconfig",
  event = { "BufReadPre", "BufNewFile" },
  dependencies = {
    "mason-org/mason.nvim",
    "mason-org/mason-lspconfig.nvim",
    "saghen/blink.cmp",
  },
  config = function()
    local tools = require("config.mason_ensure")

    -- blink teaches the server about snippet completions. "*" merges into every server.
    vim.lsp.config("*", {
      capabilities = require("blink.cmp").get_lsp_capabilities(),
    })

    vim.lsp.config("lua_ls", {
      settings = {
        Lua = {
          runtime = { version = "LuaJIT" },
          diagnostics = { globals = { "vim" } },
          workspace = {
            checkThirdParty = false,
            library = { vim.env.VIMRUNTIME },
          },
          telemetry = { enable = false },
        },
      },
    })

    vim.lsp.config("basedpyright", {
      settings = {
        basedpyright = {
          analysis = {
            -- "standard" matches VS Code / Pylance. "recommended" flags
            -- ordinary untyped imports as "partially unknown".
            typeCheckingMode = "standard",
            autoSearchPaths = true,
            diagnosticMode = "openFilesOnly",
            useLibraryCodeForTypes = true,
          },
        },
      },
    })

    -- Point tsserver at the copy mason installed with typescript-language-server,
    -- so a project does not need its own node_modules/typescript.
    vim.lsp.config("ts_ls", {
      before_init = function(_, config)
        local tsserver = vim.fn.stdpath("data")
          .. "/mason/packages/typescript-language-server/node_modules/typescript/lib/tsserver.js"
        if vim.fn.filereadable(tsserver) == 1 then
          config.init_options = vim.tbl_deep_extend("force", config.init_options or {}, {
            hostInfo = "neovim",
            tsserver = { path = tsserver },
          })
        end
      end,
    })

    require("mason-lspconfig").setup({
      ensure_installed = tools.lsp,
      -- jdtls is started by nvim-jdtls, not by vim.lsp.enable.
      automatic_enable = { exclude = { "jdtls" } },
    })

    tools.install_tools()
  end,
}
