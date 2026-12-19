-- Completion popup: LSP items, file paths, snippets, and buffer words.
-- Tab accepts, like VS Code. Ctrl-B and Ctrl-F are left for Vim (not doc-scroll).
return {
  "saghen/blink.cmp",
  version = "1.*",
  event = "InsertEnter",
  dependencies = { "rafamadriz/friendly-snippets" },
  opts = {
    keymap = {
      preset = "super-tab",
      ["<C-b>"] = { "fallback" },
      ["<C-f>"] = { "fallback" },
    },
    appearance = { nerd_font_variant = "mono" },
    sources = { default = { "lsp", "path", "snippets", "buffer" } },
    snippets = { preset = "default" },
    signature = { enabled = true },
    completion = {
      documentation = { auto_show = true, auto_show_delay_ms = 200 },
      ghost_text = { enabled = true },
      menu = { border = "rounded" },
    },
    fuzzy = { implementation = "prefer_rust_with_warning" },
  },
}
