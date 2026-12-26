-- Debugger. The UI opens when a session starts and closes when it ends.
-- Adapters: debugpy (Python), js-debug-adapter (JS/TS). Java is registered
-- by nvim-jdtls when a Java buffer attaches (lua/plugins/java.lua).
return {
  -- lazy: no event/cmd/keys here (those live in keymaps.lua). Without this,
  -- lazy.nvim would load the debugger on every startup.
  "mfussenegger/nvim-dap",
  lazy = true,
  dependencies = {
    "mason-org/mason.nvim",
    "rcarriga/nvim-dap-ui",
    "nvim-neotest/nvim-nio",
    "theHamsta/nvim-dap-virtual-text",
  },
  config = function()
    local tools = require("config.mason_ensure")
    tools.install_tools()

    local dap = require("dap")
    local dapui = require("dapui")
    if vim.g.have_nerd_font then
      dapui.setup()
    else
      dapui.setup({
        icons = { expanded = "v", collapsed = ">", current_frame = ">" },
        controls = {
          icons = {
            pause = "||",
            play = ">",
            step_into = "v",
            step_over = ">",
            step_out = "^",
            step_back = "<",
            run_last = ">>",
            terminate = "x",
            disconnect = "x",
          },
        },
      })
    end
    require("nvim-dap-virtual-text").setup({ commented = true })

    local function ui_open()
      if #vim.api.nvim_list_uis() > 0 then
        dapui.open()
      end
    end
    local function ui_close()
      if #vim.api.nvim_list_uis() > 0 then
        dapui.close()
      end
    end
    dap.listeners.after.event_initialized["dapui_config"] = ui_open
    dap.listeners.before.event_terminated["dapui_config"] = ui_close
    dap.listeners.before.event_exited["dapui_config"] = ui_close

    local mason = vim.fn.stdpath("data") .. "/mason"
    -- The adapter runs inside debugpy's own venv. The program being debugged
    -- uses the project's interpreter, so its dependencies import.
    local adapter_python = mason .. "/packages/debugpy/venv/bin/python"
    if vim.fn.executable(adapter_python) == 0 then
      adapter_python = mason .. "/packages/debugpy/venv/bin/python3"
    end
    local function project_python()
      local function usable(path)
        if path and path ~= "" and vim.fn.executable(path) == 1 then
          return path
        end
      end
      if vim.env.VIRTUAL_ENV and vim.env.VIRTUAL_ENV ~= "" then
        local from_env = usable(vim.env.VIRTUAL_ENV .. "/bin/python")
        if from_env then
          return from_env
        end
      end
      local cwd = vim.fn.getcwd()
      return usable(cwd .. "/.venv/bin/python")
        or usable(cwd .. "/venv/bin/python")
        or usable(vim.fn.exepath("python3"))
        or "python3"
    end
    dap.adapters.python = {
      type = "executable",
      command = adapter_python,
      args = { "-m", "debugpy.adapter" },
    }
    dap.configurations.python = {
      {
        type = "python",
        request = "launch",
        name = "Launch file",
        program = "${file}",
        cwd = "${workspaceFolder}",
        -- pythonPath is the debuggee. debugpy rejects a launch that also sets "python".
        pythonPath = project_python,
        console = "integratedTerminal",
        justMyCode = true,
        stopOnEntry = false,
      },
    }

    local js_adapter = mason .. "/bin/js-debug-adapter"
    dap.adapters["pwa-node"] = {
      type = "server",
      host = "localhost",
      port = "${port}",
      executable = {
        command = js_adapter,
        args = { "${port}" },
      },
    }
    local js_config = {
      {
        type = "pwa-node",
        request = "launch",
        name = "Launch file",
        program = "${file}",
        cwd = "${workspaceFolder}",
      },
    }
    dap.configurations.javascript = js_config
    dap.configurations.typescript = js_config
    dap.configurations.javascriptreact = js_config
    dap.configurations.typescriptreact = js_config
  end,
}
