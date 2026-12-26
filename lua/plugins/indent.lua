-- Indent guides, the faint vertical lines VS Code draws in indented blocks.
return {
  "lukas-reineke/indent-blankline.nvim",
  main = "ibl",
  event = { "BufReadPost", "BufNewFile" },
  opts = {
    -- "▏" (left one-eighth block) sits at the left edge of the cell, in line
    -- with the code's first column. "│" is drawn down the middle of the cell.
    indent = { char = "▏" },
    scope = { enabled = true, show_start = false, show_end = false },
    exclude = { filetypes = { "help", "NvimTree", "Trouble", "lazy", "mason" } },
  },
}
