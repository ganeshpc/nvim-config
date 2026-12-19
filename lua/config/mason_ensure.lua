-- Names passed to mason. LSP ids go to mason-lspconfig (ensure_installed).
-- Formatters and debug adapters are mason packages, installed by install_tools().
local M = {}

-- jdtls is not in this list. Mason's registry URL for it 404s (it pairs the
-- 1.64.0 version with the 1.63.0 timestamp). :JdtlsInstall fetches a milestone
-- that runs on JDK 21. See lua/plugins/java.lua.
M.lsp = { "lua_ls", "basedpyright", "ruff", "ts_ls", "eslint" }

M.tools = {
  "stylua",
  "prettierd",
  "debugpy",
  "js-debug-adapter",
  "java-debug-adapter",
  "java-test",
}

-- Install formatters and adapters that mason-lspconfig does not know about.
-- Safe to call more than once. Missing packages install in the background.
function M.install_tools()
  local ok, registry = pcall(require, "mason-registry")
  if not ok then
    return
  end
  local function pending()
    local names = {}
    for _, name in ipairs(M.tools) do
      local pkg_ok, pkg = pcall(registry.get_package, name)
      if pkg_ok and not pkg:is_installed() then
        names[#names + 1] = name
      end
    end
    return names
  end
  local function install()
    for _, name in ipairs(pending()) do
      pcall(function()
        registry.get_package(name):install()
      end)
    end
  end
  -- Already installed: don't refresh or spawn jobs on later startups.
  local known, missing = pcall(pending)
  if known and #missing == 0 then
    return
  end
  if registry.refresh then
    registry.refresh(install)
  else
    install()
  end
end

return M
