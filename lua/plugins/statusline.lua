-- Status bar: mode, git branch, diagnostics, filename, LSP client, filetype, position.
return {
  "nvim-lualine/lualine.nvim",
  event = "VeryLazy",
  dependencies = { "nvim-tree/nvim-web-devicons" },
  opts = {
    options = {
      theme = "auto",
      globalstatus = true,
      -- Branch, diagnostics, and filetype icons are Nerd Font glyphs.
      icons_enabled = vim.g.have_nerd_font,
      component_separators = { left = "│", right = "│" },
      section_separators = "",
    },
    sections = {
      lualine_a = { "mode" },
      lualine_b = { "branch", "diagnostics" },
      -- path = 2: absolute path. shorting_target = 0: never abbreviate folders.
      lualine_c = { { "filename", path = 2, shorting_target = 0 } },
      lualine_x = {
        {
          function()
            local names = {}
            for _, client in ipairs(vim.lsp.get_clients({ bufnr = 0 })) do
              names[#names + 1] = client.name
            end
            if #names == 0 then
              return ""
            end
            return table.concat(names, ", ")
          end,
          icon = "",
        },
        "filetype",
      },
      lualine_y = { "progress" },
      lualine_z = { "location" },
    },
  },
}
