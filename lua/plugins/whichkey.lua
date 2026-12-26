-- Popup of the leader keys after you press Space. Groups label the prefixes.
return {
  "folke/which-key.nvim",
  event = "VeryLazy",
  config = function()
    local wk = require("which-key")
    local opts = { delay = 300 }
    -- The default key symbols are Nerd Font glyphs. Use the key's name instead.
    if not vim.g.have_nerd_font then
      local keys = {
        Up = "Up",
        Down = "Down",
        Left = "Left",
        Right = "Right",
        C = "C-",
        M = "M-",
        D = "D-",
        S = "S-",
        CR = "CR",
        Esc = "Esc",
        ScrollWheelDown = "ScrollDown",
        ScrollWheelUp = "ScrollUp",
        NL = "NL",
        BS = "BS",
        Space = "Space",
        Tab = "Tab",
      }
      for i = 1, 12 do
        keys["F" .. i] = "F" .. i
      end
      -- "➜" is not in Terminal.app's default font. ">" is.
      opts.icons = { mappings = false, separator = ">", keys = keys }
    end
    wk.setup(opts)
    wk.add({
      -- Label only. A real <leader>a map would delay ac/af/aa while which-key waits.
      { "<leader>a", group = "AI (Claude)" },
      { "<leader>b", group = "Buffer" },
      { "<leader>c", group = "Code" },
      { "<leader>d", group = "Debug" },
      { "<leader>f", group = "Find" },
      { "<leader>g", group = "Git" },
      { "<leader>m", group = "Move" },
      { "<leader>s", group = "Session" },
      { "<leader>u", group = "UI" },
    })
  end,
}
