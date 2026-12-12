-- 本地开发时优先使用 ~/projects 下的 checkout；其它机器回退到 GitHub。
local dir = vim.fn.expand("~/projects/polkit.nvim")

if vim.fn.isdirectory(dir) == 1 then
  return {
    dir = dir,
    name = "polkit.nvim",
    lazy = false,
    opts = {},
  }
end

return {
  "lenitain/polkit.nvim",
  lazy = false,
  opts = {},
}
