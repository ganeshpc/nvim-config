-- Debugger. The UI opens when a session starts. When it ends, the output stays.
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
    -- Call stack and breakpoints: Enter or one click goes to that line. The
    -- plugin only binds "o"; its Enter and double-click mean "expand", which
    -- these two lists do not have.
    local open_keys = { open = { "o", "<CR>" }, expand = {} }
    local ui_opts = {
      element_mappings = { stacks = open_keys, breakpoints = open_keys },
    }
    if not vim.g.have_nerd_font then
      ui_opts.icons = { expanded = "v", collapsed = ">", current_frame = ">" }
      ui_opts.controls = {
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
      }
    end
    -- On release, not press: the press has moved the cursor to the clicked line.
    local last_jump = 0
    local function click_open()
      local pos = vim.fn.getmousepos()
      if pos.winid ~= vim.api.nvim_get_current_win() or pos.line ~= vim.fn.line(".") then
        return
      end
      -- Thread and file names, and blank lines, have nowhere to go.
      local text = vim.api.nvim_get_current_line()
      if not (text:match("^%s+%S") or text:match(":%d+$")) then
        return
      end
      last_jump = vim.uv.now()
      -- Called directly: a typed "o" would queue behind a double-click's second press.
      local open = vim.fn.maparg("o", "n", false, true)
      if open.callback then
        open.callback()
      end
    end
    vim.api.nvim_create_autocmd("FileType", {
      group = vim.api.nvim_create_augroup("dapui_click", { clear = true }),
      pattern = { "dapui_stacks", "dapui_breakpoints" },
      callback = function(ev)
        -- A double-click's second release arrives as <2-LeftRelease>, with a word
        -- selected. Dragging to select text is left alone.
        for _, key in ipairs({ "<LeftRelease>", "<2-LeftRelease>", "<3-LeftRelease>", "<4-LeftRelease>" }) do
          vim.keymap.set("n", key, click_open, { buffer = ev.buf, desc = "Go to line" })
          vim.keymap.set("x", key, function()
            if vim.uv.now() - last_jump < vim.o.mousetime then
              vim.cmd.normal({ "\27", bang = true })
              click_open()
            end
          end, { buffer = ev.buf, desc = "Go to line" })
        end
      end,
    })
    dapui.setup(ui_opts)

    -- Values go after the end of the line. The default, "inline", puts them in
    -- the middle of the code and pushes the rest of the line away.
    require("nvim-dap-virtual-text").setup({
      commented = true,
      virt_text_pos = "eol",
      display_callback = function(variable)
        local value = variable.value:gsub("%s+", " ")
        if vim.fn.strchars(value) > 80 then
          value = vim.fn.strcharpart(value, 0, 80) .. "…"
        end
        return variable.name .. " = " .. value
      end,
    })

    local function explorer_win()
      for _, win in ipairs(vim.api.nvim_tabpage_list_wins(0)) do
        if vim.bo[vim.api.nvim_win_get_buf(win)].filetype == "NvimTree" then
          return win
        end
      end
    end
    local function ui_open()
      if #vim.api.nvim_list_uis() > 0 then
        dapui.open()
      end
    end
    -- The program's output (the bottom panel, layout 2) stays open when it ends,
    -- so an error can be read. Only the side panels close. Shift-F5 or Space d u
    -- closes the rest; the next F5 reuses it.
    local function ui_close()
      if #vim.api.nvim_list_uis() > 0 then
        -- The explorer would take the width the side panels free up, and grow
        -- with every run. Give that width to the editor.
        local explorer = explorer_win()
        local width = explorer and vim.api.nvim_win_get_width(explorer)
        dapui.close({ layout = 1 })
        if explorer and vim.api.nvim_win_is_valid(explorer) then
          vim.api.nvim_win_set_width(explorer, width)
        end
        -- Closing the side gives its width to one bottom window. Even them out.
        dapui.open({ layout = 2, reset = true })
      end
    end

    -- Keep the newest output in view. The terminal pads its buffer with blank
    -- lines, so "the end" is the last line with text, where the error is.
    local function show_tail(buf, even_if_focused)
      if not vim.api.nvim_buf_is_valid(buf) then
        return
      end
      local lines = vim.api.nvim_buf_get_lines(buf, 0, -1, false)
      local last = #lines
      while last > 1 and not lines[last]:find("%S") do
        last = last - 1
      end
      for _, win in ipairs(vim.fn.win_findbuf(buf)) do
        if even_if_focused or win ~= vim.api.nvim_get_current_win() then
          vim.api.nvim_win_call(win, function()
            local top = math.max(1, last - vim.api.nvim_win_get_height(win) + 1)
            vim.fn.winrestview({ lnum = last, col = 0, topline = top, leftcol = 0 })
          end)
        end
      end
    end
    local tail_group = vim.api.nvim_create_augroup("dap_console_tail", { clear = true })
    vim.api.nvim_create_autocmd("TermOpen", {
      group = tail_group,
      callback = function(ev)
        if vim.bo[ev.buf].filetype ~= "dapui_console" then
          return
        end
        local pending, closed = false, false
        vim.api.nvim_buf_attach(ev.buf, false, {
          on_lines = function()
            if closed then
              return true -- detach; the next run attaches again
            end
            if not pending then
              pending = true
              vim.defer_fn(function()
                pending = false
                if not closed then
                  show_tail(ev.buf)
                end
              end, 50)
            end
          end,
        })
        vim.api.nvim_create_autocmd("TermClose", {
          group = tail_group,
          buffer = ev.buf,
          once = true,
          callback = function()
            closed = true
            -- After the last output and the panel resize have been drawn.
            vim.defer_fn(function()
              show_tail(ev.buf, true)
            end, 150)
          end,
        })
      end,
    })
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
