-- Installs LSP servers, formatters, and debug adapters into Neovim's data dir.
-- :Mason opens the UI. Packages are ensured from lua/plugins/lsp.lua and
-- lua/config/mason_ensure.lua. Nothing here uses brew, npm -g, or pip.
return {
  "mason-org/mason.nvim",
  cmd = { "Mason", "MasonInstall", "MasonUpdate", "MasonUninstall", "MasonLog" },
  config = function()
    require("mason").setup({
      PATH = "prepend",
      ui = { border = "rounded" },
    })
  end,
}
