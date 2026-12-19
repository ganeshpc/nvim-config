-- Indent guides, the faint vertical lines VS Code draws in indented blocks.
return {
  "lukas-reineke/indent-blankline.nvim",
  main = "ibl",
  event = { "BufReadPost", "BufNewFile" },
  opts = {
    indent = { char = "│" },
    scope = { enabled = true, show_start = false, show_end = false },
    exclude = { filetypes = { "help", "NvimTree", "Trouble", "lazy", "mason" } },
  },
}
