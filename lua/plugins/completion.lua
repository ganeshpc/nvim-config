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
      -- Cmd-Right arrives as Ctrl-e: close the menu, and still go to the end of the line.
      ["<C-e>"] = { function(cmp) cmp.hide() end, "fallback" },
    },
    appearance = vim.g.have_nerd_font and { nerd_font_variant = "mono" } or {
      nerd_font_variant = "mono",
      -- The menu's kind column is only an icon. Spell the kind out instead.
      kind_icons = {
        Text = "text",
        Method = "method",
        Function = "fn",
        Constructor = "ctor",
        Field = "field",
        Variable = "var",
        Property = "prop",
        Class = "class",
        Interface = "iface",
        Struct = "struct",
        Module = "mod",
        Unit = "unit",
        Value = "value",
        Enum = "enum",
        EnumMember = "enum",
        Keyword = "key",
        Constant = "const",
        Snippet = "snip",
        Color = "color",
        File = "file",
        Reference = "ref",
        Folder = "dir",
        Event = "event",
        Operator = "op",
        TypeParameter = "type",
      },
    },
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
