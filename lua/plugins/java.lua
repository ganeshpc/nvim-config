-- Java language server. One workspace directory per project, launched with JDK 21+.
-- java-debug-adapter and java-test jars are passed in as bundles so DAP can run.
--
-- Milestones 1.62 and newer require Java 25, which is not installed here.
-- 1.61.0 is the newest milestone that starts on JDK 21. Mason cannot install
-- it: its registry URL stamps every version with 202610191322, so
-- :MasonInstall jdtls@v1.61.0 404s and jdtls@v1.63.0 fetches a Java 25 build.
-- :JdtlsInstall downloads the 1.61.0 milestone, checks its sha256, and unpacks
-- it into mason's jdtls package directory.
local JDTLS_RELEASE = {
  version = "1.61.0",
  file = "jdt-language-server-1.61.0-202609031315.tar.gz",
  sha256 = "338e7e73d61836651ba2453919a0d34fa763eb4e7c03342092309bffb8934c64",
  url = "https://download.eclipse.org/jdtls/milestones/1.61.0/jdt-language-server-1.61.0-202609031315.tar.gz",
}

local TEMURIN = {
  ["21"] = "/Library/Java/JavaVirtualMachines/temurin-21.jdk/Contents/Home",
  ["24"] = "/Library/Java/JavaVirtualMachines/temurin-24.jdk/Contents/Home",
}

local function usable_jdk(path)
  if type(path) == "string" and path ~= "" and vim.fn.executable(path .. "/bin/java") == 1 then
    return path
  end
end

-- /usr/libexec/java_home is the macOS lookup. -v 21+ is preferred for the
-- JVM that launches jdtls. stderr stays in the system() result, so a miss
-- (common in a sandbox) does not print. Temurin paths are only the fallback.
local function java_home_v(spec)
  local result = vim.system({ "/usr/libexec/java_home", "-v", spec }, { text = true }):wait()
  if result.code ~= 0 then
    return nil
  end
  return usable_jdk(vim.trim(result.stdout or ""))
end

local function java_home_from_listing(major)
  local result = vim.system({ "/usr/libexec/java_home", "-V" }, { text = true }):wait()
  local text = (result.stdout or "") .. "\n" .. (result.stderr or "")
  for line in text:gmatch("[^\n]+") do
    if line:find(major .. ".", 1, true) then
      local path = line:match(" (/[^%s]+/Contents/Home)%s*$")
      local home = usable_jdk(path)
      if home then
        return home
      end
    end
  end
end

local function find_jdk(major)
  local listed = (major == "21") and (java_home_v("21+") or java_home_v("21")) or java_home_v(major)
  return listed or java_home_from_listing(major) or usable_jdk(TEMURIN[major])
end

-- vim.g.jdtls_package_dir overrides the package directory (tests use this
-- to simulate a machine where jdtls was never installed).
local function jdtls_package()
  if type(vim.g.jdtls_package_dir) == "string" and vim.g.jdtls_package_dir ~= "" then
    return vim.g.jdtls_package_dir
  end
  return vim.fn.stdpath("data") .. "/mason/packages/jdtls"
end

local function launcher_jar(dir)
  local found = vim.fn.glob(dir .. "/plugins/org.eclipse.equinox.launcher_*.jar", false, false)
  if found == "" then
    return nil
  end
  return found
end

local function install_jdtls()
  local tar_dir = vim.fn.stdpath("cache") .. "/jdtls-install"
  local tar = tar_dir .. "/" .. JDTLS_RELEASE.file
  vim.fn.mkdir(tar_dir, "p")
  local download = vim.system({
    "curl", "-fL", "--retry", "3", "-o", tar, JDTLS_RELEASE.url,
  }, { text = true }):wait()
  if download.code ~= 0 then
    vim.notify("jdtls download failed. Run :JdtlsInstall again.", vim.log.levels.ERROR)
    return
  end
  local sum = vim.system({ "shasum", "-a", "256", tar }, { text = true }):wait()
  local got = vim.split(vim.trim(sum.stdout or ""), "%s+")[1]
  if sum.code ~= 0 or got ~= JDTLS_RELEASE.sha256 then
    vim.notify("jdtls checksum mismatch. :JdtlsInstall aborted.", vim.log.levels.ERROR)
    return
  end
  local dest = vim.fn.stdpath("data") .. "/mason/packages/jdtls"
  vim.fn.delete(dest, "rf")
  vim.fn.mkdir(dest, "p")
  local unpack = vim.system({ "tar", "-xzf", tar, "-C", dest }, { text = true }):wait()
  if unpack.code ~= 0 or not launcher_jar(dest) then
    vim.notify("jdtls unpack failed. Run :JdtlsInstall again.", vim.log.levels.ERROR)
    return
  end
  vim.notify("Installed jdtls " .. JDTLS_RELEASE.version, vim.log.levels.INFO)
end

return {
  "mfussenegger/nvim-jdtls",
  ft = "java",
  cmd = "JdtlsInstall",
  dependencies = { "mason-org/mason.nvim", "mfussenegger/nvim-dap" },
  config = function()
    vim.api.nvim_create_user_command("JdtlsInstall", install_jdtls, {
      desc = "Download jdtls " .. JDTLS_RELEASE.version .. " into mason",
    })

    local function bundles()
      local root = vim.fn.stdpath("data") .. "/mason/packages"
      local found = {}
      vim.list_extend(
        found,
        vim.fn.glob(root .. "/java-debug-adapter/extension/server/com.microsoft.java.debug.plugin-*.jar", false, true)
      )
      local skip = {
        ["com.microsoft.java.test.runner-jar-with-dependencies.jar"] = true,
        ["jacocoagent.jar"] = true,
      }
      for _, jar in ipairs(vim.fn.glob(root .. "/java-test/extension/server/*.jar", false, true)) do
        if not skip[vim.fn.fnamemodify(jar, ":t")] then
          found[#found + 1] = jar
        end
      end
      return found
    end

    local function start()
      if vim.bo.buftype ~= "" then
        return
      end
      local pkg = jdtls_package()
      if not launcher_jar(pkg) then
        vim.notify_once("jdtls is not installed. Run :JdtlsInstall", vim.log.levels.WARN)
        return
      end
      local home = find_jdk("21")
      if not home then
        vim.notify_once("JDK 21+ not found. jdtls was not started.", vim.log.levels.ERROR)
        return
      end
      local config_dir = pkg .. "/config_mac_arm"
      if vim.fn.isdirectory(config_dir) == 0 then
        config_dir = pkg .. "/config_mac"
      end

      local root = require("jdtls.setup").find_root({
        ".project", "pom.xml", "build.gradle", "build.gradle.kts", "settings.gradle", ".git",
      })
      if not root or root == "" then
        root = vim.fs.dirname(vim.api.nvim_buf_get_name(0))
      end
      local workspace = vim.fn.stdpath("cache") .. "/jdtls-workspace/" .. root:gsub("[^%w]", "_")
      vim.fn.mkdir(workspace, "p")

      vim.env.JAVA_HOME = home
      local caps = vim.lsp.protocol.make_client_capabilities()
      pcall(function()
        caps = require("blink.cmp").get_lsp_capabilities(caps)
      end)

      local runtimes = { { name = "JavaSE-21", path = home, default = true } }
      local jdk24 = find_jdk("24")
      if jdk24 and jdk24 ~= home then
        runtimes[#runtimes + 1] = { name = "JavaSE-24", path = jdk24 }
      end

      require("jdtls").start_or_attach({
        name = "jdtls",
        cmd = {
          home .. "/bin/java",
          "-Declipse.application=org.eclipse.jdt.ls.core.id1",
          "-Dosgi.bundles.defaultStartLevel=4",
          "-Declipse.product=org.eclipse.jdt.ls.core.product",
          "-Dlog.protocol=true",
          "-Dlog.level=WARN",
          "-Xmx1g",
          "--add-modules=ALL-SYSTEM",
          "--add-opens", "java.base/java.util=ALL-UNNAMED",
          "--add-opens", "java.base/java.lang=ALL-UNNAMED",
          "-jar", launcher_jar(pkg),
          "-configuration", config_dir,
          "-data", workspace,
        },
        root_dir = root,
        capabilities = caps,
        settings = {
          java = {
            configuration = { runtimes = runtimes },
            eclipse = { downloadSources = false },
            maven = { downloadSources = false },
            signatureHelp = { enabled = true },
            referencesCodeLens = { enabled = false },
            implementationsCodeLens = { enabled = false },
          },
        },
        init_options = {
          bundles = bundles(),
          extendedClientCapabilities = require("jdtls").extendedClientCapabilities,
        },
        on_attach = function()
          -- Registers the java adapter. Main classes are discovered when a
          -- debug session starts, once the project is imported.
          pcall(function()
            require("jdtls").setup_dap({ hotcodereplace = "auto" })
          end)
        end,
      })
    end

    vim.api.nvim_create_autocmd("FileType", {
      group = vim.api.nvim_create_augroup("jdtls_start", { clear = true }),
      pattern = "java",
      callback = start,
    })

    if vim.bo.filetype == "java" then
      vim.api.nvim_exec_autocmds("FileType", { buffer = 0, modeline = false })
    end
  end,
}
