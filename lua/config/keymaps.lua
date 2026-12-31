-- Hybrid VS Code keys on top of Vim.
-- Not remapped, on purpose: Ctrl-W Ctrl-C Ctrl-V Ctrl-Z Ctrl-F Ctrl-D Ctrl-U Ctrl-O Ctrl-I.
-- Ctrl-B is the explorer (VS Code). Page-up is Ctrl-B in Vim; use Ctrl-U / Ctrl-D / Ctrl-F to scroll.
-- H and L (top/bottom of the window) are buffer tabs, matching the requested Shift-H / Shift-L.
-- Git hunk keys are buffer-local in lua/plugins/git.lua.
--
-- Some VS Code keys never arrive outside Ghostty (no kitty keyboard protocol,
-- no Cmd key, Option is not Alt). Each of those also has a Space fallback.
-- Press Space and wait, and which-key lists them.

local map = vim.keymap.set

-- Save without leaving the current mode. Ctrl-S is a real control character.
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
-- Ctrl-Shift-P is the same byte as Ctrl-P in Terminal.app, so Space p is the palette.
map("n", "<leader>p", "<cmd>Telescope commands<cr>", { desc = "Command palette" })
map("n", "<C-S-f>", "<cmd>Telescope live_grep<cr>", { desc = "Search in files" })
map("n", "<C-S-F>", "<cmd>Telescope live_grep<cr>", { desc = "Search in files" })

-- Explorer sidebar. Ctrl-B is also tmux's prefix, so Space e toggles it there too.
map("n", "<C-b>", "<cmd>NvimTreeToggle<cr>", { desc = "Toggle explorer" })
map("n", "<leader>e", "<cmd>NvimTreeToggle<cr>", { desc = "Toggle explorer" })
map("n", "<C-S-e>", "<cmd>NvimTreeFocus<cr>", { desc = "Focus explorer" })
map("n", "<C-S-E>", "<cmd>NvimTreeFocus<cr>", { desc = "Focus explorer" })
map("n", "<leader>E", "<cmd>NvimTreeFocus<cr>", { desc = "Focus explorer" })

-- Buffer tabs. Ctrl-Tab needs the kitty keyboard protocol (Ghostty has it).
-- Terminal.app keeps Ctrl-Tab for its own tabs. Shift-H / Shift-L, and Space b, work everywhere.
map("n", "<C-Tab>", "<cmd>BufferLineCycleNext<cr>", { desc = "Next buffer tab" })
map("n", "<C-S-Tab>", "<cmd>BufferLineCyclePrev<cr>", { desc = "Previous buffer tab" })
map("n", "<S-l>", "<cmd>BufferLineCycleNext<cr>", { desc = "Next buffer tab" })
map("n", "<S-h>", "<cmd>BufferLineCyclePrev<cr>", { desc = "Previous buffer tab" })
map("n", "<leader>bn", "<cmd>BufferLineCycleNext<cr>", { desc = "Next buffer tab" })
map("n", "<leader>bp", "<cmd>BufferLineCyclePrev<cr>", { desc = "Previous buffer tab" })

-- Terminal at the bottom. Ctrl-` is the VS Code key; many terminals cannot send it.
-- Ctrl-\ is a real control character. Space t is the one which-key shows.
-- In terminal mode, Ctrl-\ Ctrl-n still enters normal mode (see the longer map below).
map({ "n", "i", "t" }, "<C-`>", "<cmd>ToggleTerm<cr>", { desc = "Toggle terminal" })
map({ "n", "i", "t" }, "<C-\\>", "<cmd>ToggleTerm<cr>", { desc = "Toggle terminal" })
map("n", "<leader>t", "<cmd>ToggleTerm<cr>", { desc = "Toggle terminal" })
map("t", "<C-\\><C-n>", "<C-\\><C-n>", { desc = "Terminal to normal mode" })
-- Space 1 to Space 8 show or hide that numbered terminal, creating it if needed.
-- 9 is left out: it is the Run console (lua/config/runner.lua).
for i = 1, 8 do
  map("n", "<leader>" .. i, "<cmd>" .. i .. "ToggleTerm<cr>", { desc = "Toggle terminal " .. i })
end

-- Comment toggle. Neovim's built-in gc/gcc. Ctrl-/ arrives as Ctrl-_ (byte 0x1F)
-- on terminals that cannot tell them apart. Space / is listed by which-key.
map("n", "<C-/>", "gcc", { remap = true, desc = "Toggle comment" })
map("x", "<C-/>", "gc", { remap = true, desc = "Toggle comment" })
map("n", "<C-_>", "gcc", { remap = true, desc = "Toggle comment" })
map("x", "<C-_>", "gc", { remap = true, desc = "Toggle comment" })
map("n", "<leader>/", "gcc", { remap = true, desc = "Toggle comment" })
map("x", "<leader>/", "gc", { remap = true, desc = "Toggle comment" })

-- Language features. These call the LSP attached to the current buffer.
-- F2 and F12 work in Terminal.app. Shift-F12 arrives as F20 there (see below).
map("n", "<F2>", vim.lsp.buf.rename, { desc = "Rename symbol" })
map("n", "<F12>", vim.lsp.buf.definition, { desc = "Go to definition" })
map("n", "gd", vim.lsp.buf.definition, { desc = "Go to definition" })
map("n", "<S-F12>", vim.lsp.buf.references, { desc = "Go to references" })
map("n", "<F20>", vim.lsp.buf.references, { desc = "Go to references" })
map("n", "<leader>cr", vim.lsp.buf.references, { desc = "Go to references" })
-- Ctrl-. is not a control character, so Terminal.app does not send it.
map({ "n", "x" }, "<C-.>", vim.lsp.buf.code_action, { desc = "Code actions" })
map({ "n", "x" }, "<leader>ca", vim.lsp.buf.code_action, { desc = "Code actions" })
map("n", "K", vim.lsp.buf.hover, { desc = "Hover documentation" })

-- Format the whole buffer. Shift-Alt-F arrives as <M-F> or <S-M-f> on a
-- terminal that treats Option as Alt. Terminal.app types a character instead.
local function format_buffer()
  require("lazy").load({ plugins = { "conform.nvim" } })
  require("conform").format({ async = false, lsp_format = "fallback", timeout_ms = 10000 })
end
map({ "n", "x" }, "<M-F>", format_buffer, { desc = "Format document" })
map({ "n", "x" }, "<S-M-f>", format_buffer, { desc = "Format document" })
map({ "n", "x" }, "<leader>cf", format_buffer, { desc = "Format document" })

map("n", "<leader>uf", function()
  vim.g.format_on_save = not vim.g.format_on_save
  vim.notify("Format on save: " .. (vim.g.format_on_save and "on" or "off"))
end, { desc = "Toggle format on save" })

map("n", "<leader>ua", function()
  vim.g.autosave = not vim.g.autosave
  vim.notify("Autosave: " .. (vim.g.autosave and "on" or "off"))
end, { desc = "Toggle autosave" })

-- Problems panel. Ctrl-Shift-M needs the kitty protocol; Ctrl-M alone is Enter.
map("n", "<C-S-m>", "<cmd>Trouble diagnostics toggle<cr>", { desc = "Problems panel" })
map("n", "<C-S-M>", "<cmd>Trouble diagnostics toggle<cr>", { desc = "Problems panel" })
map("n", "<leader>q", "<cmd>Trouble diagnostics toggle<cr>", { desc = "Problems panel" })

-- Move the current line or the visual selection, then reindent.
-- Alt-Up / Alt-Down need Option sent as Alt. Space m k / Space m j do not.
map("n", "<M-Down>", "<cmd>move .+1<cr>==", { desc = "Move line down" })
map("n", "<M-Up>", "<cmd>move .-2<cr>==", { desc = "Move line up" })
map("i", "<M-Down>", "<Esc><cmd>move .+1<cr>==gi", { desc = "Move line down" })
map("i", "<M-Up>", "<Esc><cmd>move .-2<cr>==gi", { desc = "Move line up" })
map("x", "<M-Down>", ":move '>+1<cr>gv=gv", { silent = true, desc = "Move selection down" })
map("x", "<M-Up>", ":move '<-2<cr>gv=gv", { silent = true, desc = "Move selection up" })
map("n", "<leader>mj", "<cmd>move .+1<cr>==", { desc = "Move line down" })
map("n", "<leader>mk", "<cmd>move .-2<cr>==", { desc = "Move line up" })
map("x", "<leader>mj", ":move '>+1<cr>gv=gv", { silent = true, desc = "Move selection down" })
map("x", "<leader>mk", ":move '<-2<cr>gv=gv", { silent = true, desc = "Move selection up" })

-- Debugger. Plugins load on first use so startup stays fast.
-- F5, F9, F10, F11, F12 work in Terminal.app. Shift-F5 arrives as F13,
-- Shift-F11 as F19. Ctrl-F5 is not sent; Space r runs the file.
local function dap_call(method)
  return function()
    require("lazy").load({ plugins = { "nvim-dap" } })
    require("dap")[method]()
  end
end
map("n", "<F5>", dap_call("continue"), { desc = "Start or continue debugging" })
map("n", "<S-F5>", dap_call("terminate"), { desc = "Stop debugging" })
map("n", "<F13>", dap_call("terminate"), { desc = "Stop debugging" })
map("n", "<leader>ds", dap_call("terminate"), { desc = "Stop debugging" })
map("n", "<F9>", dap_call("toggle_breakpoint"), { desc = "Toggle breakpoint" })
map("n", "<F10>", dap_call("step_over"), { desc = "Step over" })
map("n", "<F11>", dap_call("step_into"), { desc = "Step into" })
map("n", "<S-F11>", dap_call("step_out"), { desc = "Step out" })
map("n", "<F19>", dap_call("step_out"), { desc = "Step out" })
map("n", "<leader>do", dap_call("step_out"), { desc = "Step out" })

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
-- The Ctrl versions above keep working too. Terminal.app keeps Cmd for itself.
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
-- Back and forward through the jump list, same as Ctrl-o and Ctrl-i. Also unbound
-- in ~/.config/ghostty/config, where they would otherwise move between splits.
map("n", "<D-M-Left>", "<C-o>", { desc = "Go back" })
map("n", "<D-M-Right>", "<C-i>", { desc = "Go forward" })

-- Diff view (gitsigns hunk keys are set per buffer in lua/plugins/git.lua).
map("n", "<leader>gd", "<cmd>DiffviewOpen<cr>", { desc = "Open diff view" })
map("n", "<leader>gD", "<cmd>DiffviewClose<cr>", { desc = "Close diff view" })
