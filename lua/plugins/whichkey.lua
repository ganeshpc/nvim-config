-- Popup of the leader keys after you press Space. Groups label the prefixes.
return {
  "folke/which-key.nvim",
  event = "VeryLazy",
  config = function()
    local wk = require("which-key")
    wk.setup({ delay = 300 })
    wk.add({
      { "<leader>f", group = "Find" },
      { "<leader>g", group = "Git" },
      { "<leader>s", group = "Session" },
      { "<leader>u", group = "UI" },
    })
  end,
}
