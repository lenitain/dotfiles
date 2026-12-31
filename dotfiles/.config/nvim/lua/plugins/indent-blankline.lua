return {
  "lukas-reineke/indent-blankline.nvim",
  event = { "BufReadPost", "BufNewFile" },
  main = "ibl",
  opts = {
    -- 空格和 Tab 都按缩进层级完整画线，不因跳级截断
    indent = { char = "│", smart_indent_cap = false },
    scope = { enabled = true },
  },
}
