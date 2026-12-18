-- 本地开发时优先使用 ~/projects 下的 checkout；其它机器回退到 GitHub。
-- 常规 nvim 不加载，由 polkit-agentd 的 ui.command 显式 lazy.load。
local dir = vim.fn.expand("~/projects/polkit.nvim")

if vim.fn.isdirectory(dir) == 1 then
  return {
    dir = dir,
    name = "polkit.nvim",
    lazy = true,
    opts = {},
  }
end

return {
  "lenitain/polkit.nvim",
  lazy = true,
  opts = {},
}
