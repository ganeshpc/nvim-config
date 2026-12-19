-- Buffer tabs along the top. The explorer offset keeps them from sliding under the sidebar.
return {
  "akinsho/bufferline.nvim",
  event = "VeryLazy",
  dependencies = { "nvim-tree/nvim-web-devicons" },
  cmd = { "BufferLineCycleNext", "BufferLineCyclePrev" },
  opts = {
    options = {
      mode = "buffers",
      diagnostics = "nvim_lsp",
      separator_style = "thin",
      always_show_bufferline = true,
      show_buffer_close_icons = true,
      show_close_icon = false,
      offsets = {
        {
          filetype = "NvimTree",
          text = "Explorer",
          separator = true,
          text_align = "left",
        },
      },
    },
  },
}
