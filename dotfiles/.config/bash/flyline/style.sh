# flyline 的配色：Gruvbox Material Dark Medium 的全部 12 个槽位。
# 颜色值只有 theme/ 一份（conf.d/fzf.sh 也读它），改色只改那里。
# 没列出的槽位（normal-text、markdown-*、tutorial-hint、key-sequence-style）保持默认，
# 只在帮助/changelog 里可见。

. "${BASH_CONFIG_HOME:-$HOME/.config/bash}/theme/gruvbox_material.sh"

flyline set-style \
    recognised-command="#$GRUVBOX_MATERIAL_BLUE" \
    unrecognised-command="#$GRUVBOX_MATERIAL_RED" \
    single-quoted-text="#$GRUVBOX_MATERIAL_YELLOW" \
    double-quoted-text="#$GRUVBOX_MATERIAL_YELLOW" \
    comment="#$GRUVBOX_MATERIAL_COMMENT" \
    inline-suggestion="#$GRUVBOX_MATERIAL_COMMENT" \
    env-var="#$GRUVBOX_MATERIAL_PURPLE" \
    bash-reserved="#$GRUVBOX_MATERIAL_PURPLE" \
    selected-text="on #$GRUVBOX_MATERIAL_SELECTION" \
    matching-char="bold underline #$GRUVBOX_MATERIAL_GREEN" \
    opening-and-closing-pair="bold underline #$GRUVBOX_MATERIAL_GREEN" \
    secondary-text="#$GRUVBOX_MATERIAL_COMMENT"
