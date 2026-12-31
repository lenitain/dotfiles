-- ~/.config/nvim/lua/plugins/colorscheme.lua
--
-- 配色基准：sainnhe/gruvbox-material（dark + medium background + material foreground）。
-- 直接使用官方插件与上游默认选项：
--   palette: autoload/gruvbox_material.vim#L91-L113（medium/dark）、
--            #L184-L199（material/dark）、#L281-L285（grey）
--   高亮映射: colors/gruvbox-material.vim
-- 终端 16 色也由插件按 colors/gruvbox-material.vim#L624-L655 写入
-- g:terminal_color_0..15，与 foot.ini 的 regular / bright 保持同一组值。
return {
  {
    "sainnhe/gruvbox-material",
    lazy = false,
    priority = 1000,
    config = function()
      -- 上游默认：background = "medium"（autoload/gruvbox_material.vim:17）
      vim.g.gruvbox_material_background = "medium"
      -- 上游默认：foreground = "material"（:18）
      vim.g.gruvbox_material_foreground = "material"
      -- 上游默认：diagnostic_virtual_text = "grey"（:38）——
      -- 诊断虚影文字一律 grey1，而不是按级别染色。
      vim.g.gruvbox_material_diagnostic_virtual_text = "grey"
      -- 上游默认：ui_contrast = "low"（:29）
      vim.g.gruvbox_material_ui_contrast = "low"
      vim.cmd.colorscheme("gruvbox-material")
    end,
  },
}
