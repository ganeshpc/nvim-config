-- nvim-treesitter main branch (the rewrite). Parsers are compiled with the
-- tree-sitter CLI. Highlighting starts from a FileType autocmd, not from the
-- old setup({ highlight = { enable = true } }) API.
return {
  "nvim-treesitter/nvim-treesitter",
  branch = "main",
  lazy = false,
  build = ":TSUpdate",
  config = function()
    local parsers = {
      "bash", "c", "diff", "html", "java", "javascript", "json", "lua", "luadoc",
      "markdown", "markdown_inline", "python", "query", "regex", "toml",
      "tsx", "typescript", "vim", "vimdoc", "yaml",
    }

    -- install() is async and a no-op for parsers that are already present.
    -- Only call it when something is missing so startup stays quiet.
    local ts = require("nvim-treesitter")
    local have = {}
    for _, lang in ipairs(ts.get_installed()) do
      have[lang] = true
    end
    local missing = {}
    for _, lang in ipairs(parsers) do
      if not have[lang] then
        missing[#missing + 1] = lang
      end
    end
    if #missing > 0 then
      ts.install(missing)
    end

    vim.api.nvim_create_autocmd("FileType", {
      group = vim.api.nvim_create_augroup("treesitter_start", { clear = true }),
      callback = function(args)
        if pcall(vim.treesitter.start, args.buf) then
          vim.bo[args.buf].indentexpr = "v:lua.require'nvim-treesitter'.indentexpr()"
        end
      end,
    })
  end,
}
