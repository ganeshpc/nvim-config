-- File explorer on the left: icons (nvim-web-devicons) and git status.
-- Toggle with Ctrl-B, focus with Ctrl-Shift-E (see lua/config/keymaps.lua).
-- Opens at startup like VS Code's sidebar; the cursor stays in the editor.
return {
  "nvim-tree/nvim-tree.lua",
  dependencies = { "nvim-tree/nvim-web-devicons" },
  lazy = false,
  config = function(_, opts)
    require("nvim-tree").setup(opts)

    -- The explorer stays in Normal mode: no Insert, Replace, Visual or Select,
    -- also when it is entered by a click while typing in a file.
    vim.api.nvim_create_autocmd({ "ModeChanged", "BufEnter", "WinEnter" }, {
      group = vim.api.nvim_create_augroup("explorer_normal_mode", { clear = true }),
      callback = function()
        if vim.bo.filetype ~= "NvimTree" then
          return
        end
        -- Scheduled: the mode cannot be changed from inside the change.
        vim.schedule(function()
          if vim.bo.filetype ~= "NvimTree" then
            return
          end
          local mode = vim.api.nvim_get_mode().mode
          if mode:find("^[iR]") then
            vim.cmd.stopinsert()
          elseif mode:find("^[vV\22sS\19]") then
            vim.cmd.normal({ "\27", bang = true })
          end
        end)
      end,
    })

    vim.api.nvim_create_autocmd("VimEnter", {
      group = vim.api.nvim_create_augroup("explorer_on_start", { clear = true }),
      once = true,
      callback = function()
        local buf = vim.api.nvim_get_current_buf()
        local arg = vim.fn.argc() > 0 and vim.fn.argv(0) or ""
        -- Not for git commit messages, diffs, or reading from stdin.
        if vim.o.diff or vim.tbl_contains({ "gitcommit", "gitrebase" }, vim.bo[buf].filetype)
          or vim.g.explorer_started_with_stdin then
          return
        end
        -- `nvim some/dir`: make it the cwd and replace the directory buffer with an empty one.
        if arg ~= "" and vim.fn.isdirectory(arg) == 1 then
          vim.cmd.cd(arg)
          vim.cmd.enew()
          vim.api.nvim_buf_delete(buf, { force = true })
        end
        -- After :cd, before the tree. Two turns, on purpose:
        -- 1. :source must not run inside this autocmd. Filetype detection
        --    does not run from a non-nested autocmd, so treesitter, LSP,
        --    and the buffer tabs would never start.
        -- 2. On Neovim 0.13, nvim-tree closes every tree window from
        --    SessionLoadPost, one turn after the session loads. Open the
        --    tree after that close, and do not move the cursor into it.
        vim.schedule(function()
          require("config.session").restore()
          vim.schedule(function()
            require("nvim-tree.api").tree.toggle({ focus = false })
          end)
        end)
      end,
    })
    vim.api.nvim_create_autocmd("StdinReadPre", {
      group = "explorer_on_start",
      once = true,
      callback = function()
        vim.g.explorer_started_with_stdin = true
      end,
    })
  end,
  opts = {
    -- Keep the default keys, and add VS Code-style single click:
    -- one click opens a file or expands/collapses a folder.
    on_attach = function(bufnr)
      local api = require("nvim-tree.api")
      api.config.mappings.default_on_attach(bufnr)
      -- Keys that would leave Normal mode do nothing (see explorer_normal_mode above).
      for _, key in ipairs({ "i", "A", "v", "V", "gi", "gI", "gv", "gh", "gH", "gR" }) do
        vim.keymap.set("n", key, "<Nop>", { buffer = bufnr, nowait = true })
      end
      vim.keymap.set("n", "<LeftRelease>", function()
        -- Only act when the click landed inside the tree (not e.g. a window-border drag).
        local pos = vim.fn.getmousepos()
        if pos.winid == vim.api.nvim_get_current_win() and pos.line > 0 then
          api.node.open.edit()
        end
      end, { buffer = bufnr, noremap = true, silent = true, nowait = true, desc = "nvim-tree: Open (single click)" })
      -- The top line is the opened folder. By default, opening it moves the tree and
      -- the working directory up to the parent. Make it a plain title, like VS Code.
      -- "-" still goes up on purpose.
      for _, key in ipairs({
        "<LeftRelease>", "<2-LeftMouse>", "<2-RightMouse>", "<CR>", "o", "O", "<Tab>",
        "<C-e>", "<C-v>", "<C-x>", "<C-t>", "<C-]>",
      }) do
        -- The tree is not the current buffer yet, and maparg() only reads that one.
        local default = vim.api.nvim_buf_call(bufnr, function()
          return vim.fn.maparg(key, "n", false, true)
        end)
        if default.buffer == 1 and default.callback then
          vim.keymap.set("n", key, function()
            if vim.api.nvim_win_get_cursor(0)[1] > 1 then
              default.callback()
            end
          end, { buffer = bufnr, noremap = true, silent = true, nowait = true, desc = default.desc })
        end
      end
    end,
    view = { width = 32, side = "left" },
    hijack_netrw = true,
    -- Directory arguments are handled in the VimEnter autocmd above.
    hijack_directories = { enable = false },
    git = { enable = true },
    renderer = {
      group_empty = true,
      root_folder_label = ":~", -- the default adds "/.."
      icons = vim.g.have_nerd_font and {
        show = { git = true, file = true, folder = true, folder_arrow = true },
      } or {
        -- Folder and file glyphs are private-use. Arrows and git marks below
        -- are ordinary characters the default Terminal.app font can draw.
        web_devicons = { file = { enable = false }, folder = { enable = false } },
        show = { git = true, file = false, folder = false, folder_arrow = true },
        symlink_arrow = " -> ",
        glyphs = {
          bookmark = "*",
          folder = { arrow_closed = ">", arrow_open = "v" },
          git = {
            unstaged = "x",
            staged = "+",
            unmerged = "!",
            renamed = ">",
            untracked = "*",
            deleted = "-",
            ignored = ".",
          },
        },
      },
    },
    update_focused_file = { enable = true },
    filters = { dotfiles = false },
    actions = { open_file = { quit_on_open = false } },
  },
}
