-- Problems panel (diagnostics list). Toggle with Ctrl-Shift-M or Space q.
return {
  "folke/trouble.nvim",
  cmd = { "Trouble" },
  opts = function()
    -- Open the panel even when it is empty. Otherwise Trouble only prints
    -- "No results" and waits for Enter, so the key looks like it did nothing.
    local opts = { focus = true, open_no_results = true, warn_no_results = false }
    if vim.g.have_nerd_font then
      return opts
    end
    -- Every default glyph here is a Nerd Font icon.
    local kind = {
      Array = "arr",
      Boolean = "bool",
      Class = "class",
      Constant = "const",
      Constructor = "ctor",
      Enum = "enum",
      EnumMember = "enum",
      Event = "event",
      Field = "field",
      File = "file",
      Function = "fn",
      Interface = "iface",
      Key = "key",
      Method = "method",
      Module = "mod",
      Namespace = "ns",
      Null = "null",
      Number = "num",
      Object = "obj",
      Operator = "op",
      Package = "pkg",
      Property = "prop",
      String = "str",
      Struct = "struct",
      TypeParameter = "type",
      Variable = "var",
    }
    opts.icons = {
      indent = {
        top = "| ",
        middle = "|-",
        last = "`-",
        fold_open = "v ",
        fold_closed = "> ",
        ws = "  ",
      },
      folder_closed = "> ",
      folder_open = "v ",
      kinds = kind,
    }
    return opts
  end,
}
