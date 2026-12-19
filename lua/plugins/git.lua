-- Gutter markers, inline blame, hunk actions, and a full-screen diff.
return {
  {
    "lewis6991/gitsigns.nvim",
    event = { "BufReadPre", "BufNewFile" },
    opts = {
      current_line_blame = false,
      on_attach = function(bufnr)
        local gs = package.loaded.gitsigns
        local function bmap(mode, lhs, rhs, desc)
          vim.keymap.set(mode, lhs, rhs, { buffer = bufnr, desc = desc })
        end
        bmap("n", "<leader>gb", gs.toggle_current_line_blame, "Toggle git blame")
        bmap("n", "<leader>gp", gs.preview_hunk, "Preview hunk")
        bmap("n", "<leader>gs", gs.stage_hunk, "Stage hunk")
        bmap("n", "<leader>gr", gs.reset_hunk, "Reset hunk")
        bmap("n", "]c", function()
          gs.nav_hunk("next")
        end, "Next hunk")
        bmap("n", "[c", function()
          gs.nav_hunk("prev")
        end, "Previous hunk")
      end,
    },
  },
  {
    "sindrets/diffview.nvim",
    cmd = { "DiffviewOpen", "DiffviewClose", "DiffviewToggleFiles" },
    dependencies = { "nvim-lua/plenary.nvim" },
  },
}
