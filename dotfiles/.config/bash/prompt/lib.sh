# 提示符共用底座：终端调色板配色、ANSI 可见宽度、片段拼接。
# 由 ps1.sh 与 hooks.sh 各自 source。

# pure 的颜色用终端调色板的 ANSI 名（blue/magenta/red/yellow/brblack），
# 不写死十六进制：终端的 Gruvbox Material 调色板一改，提示符跟着变。
__bash_prompt_color_blue=$'\e[34m'
__bash_prompt_color_magenta=$'\e[35m'
__bash_prompt_color_red=$'\e[31m'
__bash_prompt_color_green=$'\e[32m'
__bash_prompt_color_yellow=$'\e[33m'
__bash_prompt_color_white=$'\e[37m'
__bash_prompt_color_mute=$'\e[90m'
__bash_prompt_color_reset=$'\e[0m'

__bash_prompt_symbol='❯'
# 符号行上的其它符号：
#   root 前缀 #（pure_symbol_prefix_root_prompt）
#   退出码前缀 ✗（U+2717，Intel One Mono 有；✖ U+2716 不在 Intel One Mono 里）
#   管道各段之间仍然用 |，它在这里只表示管道分隔
__bash_prompt_symbol_root='#'
__bash_prompt_symbol_exit_status='✗'
__bash_prompt_symbol_pipestatus='|'
# ANSI SGR 的 ERE。必须存成变量：[[ =~ ]] 里直接写带引号的模式会被当字面量。
__bash_prompt_ansi_pattern=$'\e''\[[0-9;]*m'

# 动态文本进 PS1 前必须过这里。PS1 默认会做参数/命令替换，目录名、会话名、
# venv 名都可能含 $、反引号、反斜杠或控制字符。
#   $       后插一个只重置背景的 SGR（提示符没有背景色，所以不可见），打断 $( / ${
#   反引号  前加反斜杠；PS1 会显示字面反引号，不触发替换
#   反斜杠  双写，阻止 \u \w \e \[ \] 被当 prompt 转义
#   控制字符 删掉；ESC/BEL/换行不能进终端
# \e[49m 是 SGR，__bash_prompt_visible_length 会把它算 0 宽。
__bash_prompt_ansi_noop=$'\e[49m'
__bash_prompt_escape() {
    local value=${1-}
    value=${value//[[:cntrl:]]/}
    value=${value//\\/\\\\}
    value=${value//\`/\\\`}
    value=${value//\$/\$$__bash_prompt_ansi_noop}
    REPLY=$value
}

# 标题/OSC 7 不是 PS1，不能套 __bash_prompt_escape；它们只需要去掉控制字符。
__bash_prompt_strip_control() {
    REPLY=${1-}
    REPLY=${REPLY//[[:cntrl:]]/}
}

# $PWD 的显示形式：只把完整的 $HOME 路径段换成 ~，/home/user2 不能变成 ~2。
__bash_prompt_home_path() {
    if [ "$PWD" = "$HOME" ]; then
        REPLY='~'
    elif [[ $PWD == "$HOME"/* ]]; then
        REPLY="~${PWD#"$HOME"}"
    else
        REPLY=$PWD
    fi
}

__bash_prompt_join_into() {
    local separator=${1-}
    [ $# -gt 0 ] && shift
    local joined='' part
    for part in "$@"; do
        [ -n "$part" ] || continue
        joined+="${joined:+$separator}$part"
    done
    REPLY=$joined
}

__bash_prompt_visible_length() {
    local text=${1-}
    text=${text//\\[}
    text=${text//\\]}
    while [[ $text =~ $__bash_prompt_ansi_pattern ]]; do
        text=${text/"${BASH_REMATCH[0]}"/}
    done
    REPLY=${#text}
}


