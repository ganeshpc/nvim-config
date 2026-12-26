-- Hybrid VS Code keys on top of Vim.
-- Not remapped, on purpose: Ctrl-W Ctrl-C Ctrl-V Ctrl-Z Ctrl-F Ctrl-D Ctrl-U Ctrl-O Ctrl-I.
-- Ctrl-B is the explorer (VS Code). Page-up is Ctrl-B in Vim; use Ctrl-U / Ctrl-D / Ctrl-F to scroll.
-- H and L (top/bottom of the window) are buffer tabs, matching the requested Shift-H / Shift-L.
-- Git hunk keys are buffer-local in lua/plugins/git.lua.

local map = vim.keymap.set

-- Save without leaving the current mode.
map({ "n", "i", "x" }, "<C-s>", "<cmd>write<cr>", { desc = "Save file" })

-- Find / palette / search. Telescope loads when the command runs (cmd = "Telescope").
map("n", "<C-p>", "<cmd>Telescope find_files<cr>", { desc = "Find files" })
map("n", "<leader>ff", "<cmd>Telescope find_files<cr>", { desc = "Find files" })
map("n", "<leader>fg", "<cmd>Telescope live_grep<cr>", { desc = "Live grep" })
map("n", "<leader>fb", "<cmd>Telescope buffers<cr>", { desc = "Buffers" })
map("n", "<leader>fh", "<cmd>Telescope help_tags<cr>", { desc = "Help tags" })
map("n", "<leader>fr", "<cmd>Telescope oldfiles<cr>", { desc = "Recent files" })
map("n", "<C-S-p>", "<cmd>Telescope commands<cr>", { desc = "Command palette" })
map("n", "<C-S-P>", "<cmd>Telescope commands<cr>", { desc = "Command palette" })
map("n", "<C-S-f>", "<cmd>Telescope live_grep<cr>", { desc = "Search in files" })
map("n", "<C-S-F>", "<cmd>Telescope live_grep<cr>", { desc = "Search in files" })

-- Explorer sidebar.
map("n", "<C-b>", "<cmd>NvimTreeToggle<cr>", { desc = "Toggle explorer" })
map("n", "<C-S-e>", "<cmd>NvimTreeFocus<cr>", { desc = "Focus explorer" })
map("n", "<C-S-E>", "<cmd>NvimTreeFocus<cr>", { desc = "Focus explorer" })

-- Buffer tabs. Ctrl-Tab needs the kitty keyboard protocol (Ghostty has it).
-- Shift-H / Shift-L are the fallback when the terminal keeps Ctrl-Tab.
map("n", "<C-Tab>", "<cmd>BufferLineCycleNext<cr>", { desc = "Next buffer tab" })
map("n", "<C-S-Tab>", "<cmd>BufferLineCyclePrev<cr>", { desc = "Previous buffer tab" })
map("n", "<S-l>", "<cmd>BufferLineCycleNext<cr>", { desc = "Next buffer tab" })
map("n", "<S-h>", "<cmd>BufferLineCyclePrev<cr>", { desc = "Previous buffer tab" })

-- Terminal at the bottom. Ctrl-` is the VS Code key; many terminals cannot send it.
-- <C-\> is the fallback. In terminal mode, <C-\><C-n> still enters normal mode.
map({ "n", "i", "t" }, "<C-`>", "<cmd>ToggleTerm<cr>", { desc = "Toggle terminal" })
map({ "n", "i", "t" }, "<C-\\>", "<cmd>ToggleTerm<cr>", { desc = "Toggle terminal" })
map("t", "<C-\\><C-n>", "<C-\\><C-n>", { desc = "Terminal to normal mode" })

-- Comment toggle. Neovim's built-in gc/gcc. <C-_> is what Ctrl-/ arrives as
-- on terminals that do not distinguish it from Ctrl-_.
map("n", "<C-/>", "gcc", { remap = true, desc = "Toggle comment" })
map("x", "<C-/>", "gc", { remap = true, desc = "Toggle comment" })
map("n", "<C-_>", "gcc", { remap = true, desc = "Toggle comment" })
map("x", "<C-_>", "gc", { remap = true, desc = "Toggle comment" })

-- Language features. These call the LSP attached to the current buffer.
map("n", "<F2>", vim.lsp.buf.rename, { desc = "Rename symbol" })
map("n", "<F12>", vim.lsp.buf.definition, { desc = "Go to definition" })
map("n", "<S-F12>", vim.lsp.buf.references, { desc = "Go to references" })
map({ "n", "x" }, "<C-.>", vim.lsp.buf.code_action, { desc = "Code actions" })
map("n", "K", vim.lsp.buf.hover, { desc = "Hover documentation" })

-- Format the whole buffer. Shift-Alt-F arrives as <M-F> or <S-M-f> depending on the terminal.
local function format_buffer()
  require("lazy").load({ plugins = { "conform.nvim" } })
  require("conform").format({ async = false, lsp_format = "fallback", timeout_ms = 10000 })
end
map({ "n", "x" }, "<M-F>", format_buffer, { desc = "Format document" })
map({ "n", "x" }, "<S-M-f>", format_buffer, { desc = "Format document" })

map("n", "<leader>uf", function()
  vim.g.format_on_save = not vim.g.format_on_save
  vim.notify("Format on save: " .. (vim.g.format_on_save and "on" or "off"))
end, { desc = "Toggle format on save" })

-- Problems panel. Ctrl-Shift-M needs the kitty protocol; Ctrl-M alone is Enter.
map("n", "<C-S-m>", "<cmd>Trouble diagnostics toggle<cr>", { desc = "Problems panel" })
map("n", "<C-S-M>", "<cmd>Trouble diagnostics toggle<cr>", { desc = "Problems panel" })

-- Move the current line or the visual selection, then reindent.
map("n", "<M-Down>", "<cmd>move .+1<cr>==", { desc = "Move line down" })
map("n", "<M-Up>", "<cmd>move .-2<cr>==", { desc = "Move line up" })
map("i", "<M-Down>", "<Esc><cmd>move .+1<cr>==gi", { desc = "Move line down" })
map("i", "<M-Up>", "<Esc><cmd>move .-2<cr>==gi", { desc = "Move line up" })
map("x", "<M-Down>", ":move '>+1<cr>gv=gv", { silent = true, desc = "Move selection down" })
map("x", "<M-Up>", ":move '<-2<cr>gv=gv", { silent = true, desc = "Move selection up" })

-- Debugger. Plugins load on first use so startup stays fast.
local function dap_call(method)
  return function()
    require("lazy").load({ plugins = { "nvim-dap" } })
    require("dap")[method]()
  end
end
map("n", "<F5>", dap_call("continue"), { desc = "Start or continue debugging" })
map("n", "<S-F5>", dap_call("terminate"), { desc = "Stop debugging" })
map("n", "<F9>", dap_call("toggle_breakpoint"), { desc = "Toggle breakpoint" })
map("n", "<F10>", dap_call("step_over"), { desc = "Step over" })
map("n", "<F11>", dap_call("step_into"), { desc = "Step into" })
map("n", "<S-F11>", dap_call("step_out"), { desc = "Step out" })

-- Run without debugging (VS Code: Ctrl-F5, and the ▶ Run button in the window bar).
-- F5 above stays the debugger. <leader>r is the same run, for terminals that
-- cannot send Ctrl-F5. which-key shows the "Run file" description on Space.
map("n", "<C-F5>", function()
  require("config.runner").run()
end, { desc = "Run file" })
map("n", "<leader>r", function()
  require("config.runner").run()
end, { desc = "Run file" })

-- Drop the saved window layout for this folder. It is not written again on exit.
map("n", "<leader>sf", function()
  require("config.session").forget()
end, { desc = "Forget folder session" })

-- macOS Cmd (<D-…>) versions of the VS Code keys. The terminal must pass Cmd
-- through: Ghostty does for any Cmd combo it has no binding of its own for.
-- The Ctrl versions above keep working too.
map({ "n", "i", "x" }, "<D-s>", "<cmd>write<cr>", { desc = "Save file" })
map("n", "<D-p>", "<cmd>Telescope find_files<cr>", { desc = "Find files" })
map("n", "<D-b>", "<cmd>NvimTreeToggle<cr>", { desc = "Toggle explorer" })
map("n", "<D-S-e>", "<cmd>NvimTreeFocus<cr>", { desc = "Focus explorer" })
map("n", "<D-/>", "gcc", { remap = true, desc = "Toggle comment" })
map("x", "<D-/>", "gc", { remap = true, desc = "Toggle comment" })
map({ "n", "x" }, "<D-.>", vim.lsp.buf.code_action, { desc = "Code actions" })
map("n", "<D-S-m>", "<cmd>Trouble diagnostics toggle<cr>", { desc = "Problems panel" })
-- These two are unbound in ~/.config/ghostty/config so Ghostty passes them on.
map("n", "<D-S-p>", "<cmd>Telescope commands<cr>", { desc = "Command palette" })
map("n", "<D-S-f>", "<cmd>Telescope live_grep<cr>", { desc = "Search in files" })

-- Diff view (gitsigns hunk keys are set per buffer in lua/plugins/git.lua).
map("n", "<leader>gd", "<cmd>DiffviewOpen<cr>", { desc = "Open diff view" })
map("n", "<leader>gD", "<cmd>DiffviewClose<cr>", { desc = "Close diff view" })
