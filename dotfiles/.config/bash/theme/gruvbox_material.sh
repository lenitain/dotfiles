# Gruvbox Material Dark Medium 调色板（bash 侧唯一来源）。
#
# conf.d/flyline.sh 的 set-style 和 conf.d/fzf.sh 的 FZF_DEFAULT_OPTS 都从这里取
# 十六进制值，改色只改这一份。只放颜色，不导出：如何使用由各自的配置文件决定。
#
# 色值取上游 sainnhe/gruvbox-material（dark + medium background + material foreground）：
#   palette: autoload/gruvbox_material.vim#L91-L113（medium/dark）、
#            #L184-L199（material/dark）、#L281-L285（grey）
#   选中/悬停底色取上游 Visual 默认 grey background → bg3
#   （colors/gruvbox-material.vim#L297），前景保持原色。

GRUVBOX_MATERIAL_FG=d4be98
GRUVBOX_MATERIAL_BG=282828
GRUVBOX_MATERIAL_BG_PLUS=32302f
GRUVBOX_MATERIAL_SELECTION=45403d
GRUVBOX_MATERIAL_COMMENT=928374
GRUVBOX_MATERIAL_RED=ea6962
GRUVBOX_MATERIAL_ORANGE=e78a4e
GRUVBOX_MATERIAL_YELLOW=d8a657
GRUVBOX_MATERIAL_GREEN=a9b665
GRUVBOX_MATERIAL_AQUA=89b482
GRUVBOX_MATERIAL_PURPLE=d3869b
GRUVBOX_MATERIAL_BLUE=7daea3
