-- Buffer tabs along the top. The explorer offset keeps them from sliding under the sidebar.
return {
  "akinsho/bufferline.nvim",
  event = "VeryLazy",
  dependencies = { "nvim-tree/nvim-web-devicons" },
  cmd = { "BufferLineCycleNext", "BufferLineCyclePrev" },
  opts = function()
    local options = {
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
    }
    -- File-type and close glyphs are private-use. "x" and "<" are not.
    if not vim.g.have_nerd_font then
      options.show_buffer_icons = false
      options.buffer_close_icon = "x"
      options.left_trunc_marker = "<"
      options.right_trunc_marker = ">"
    end
    return { options = options }
  end,
}
