-- Gutter markers, inline blame, hunk actions, and a full-screen diff.
local function plain_signs(untracked)
  local signs = {
    add = { text = "|" },
    change = { text = "~" },
    delete = { text = "_" },
    topdelete = { text = "^" },
    changedelete = { text = "~" },
  }
  if untracked then
    signs.untracked = { text = "?" }
  end
  return signs
end

return {
  {
    "lewis6991/gitsigns.nvim",
    event = { "BufReadPre", "BufNewFile" },
    opts = {
      current_line_blame = false,
      -- The default marks are box-drawing characters. ASCII shows up in any font.
      signs = not vim.g.have_nerd_font and plain_signs(true) or nil,
      signs_staged = not vim.g.have_nerd_font and plain_signs(false) or nil,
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
    opts = not vim.g.have_nerd_font and {
      use_icons = false,
      icons = { folder_closed = ">", folder_open = "v" },
      signs = { fold_closed = ">", fold_open = "v", done = "+" },
    } or nil,
  },
}
