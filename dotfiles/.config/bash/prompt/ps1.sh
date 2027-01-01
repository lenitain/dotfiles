# PS1 构建：会话段 + cwd + 仓库段 + 符号行，本身不输出内容。
# 由 conf.d/prompt.sh 挂在 PROMPT_COMMAND 第一位，每次提示符重建一次 PS1。
. "${BASH_SOURCE[0]%/*}/lib.sh"

# 照 pure（zsh 上游）的两行布局在 bash 里重写的提示符。
# 只在 PROMPT_COMMAND 里运行：结果写进 PS1，本身不输出内容。

# cwd 永远完整显示，只把 $HOME 写成 ~，不做任何缩略。
# 放不下就在仓库段前插一个换行，让仓库段整体到下一行；
# 路径本身超过终端宽度时只能让终端折行。

# 最近一层仓库根上的标记决定仓库类型：.jj → jj，否则 .git → git（共置仓库按 jj）。
# 按物理路径向上找：$PWD 是逻辑路径，jj/git 自己按物理路径解析。
__bash_prompt_repo_kind() {
    local dir parent
    dir=$(pwd -P)
    while :; do
        [ -e "$dir/.jj" ] && { REPLY=jj; return 0; }
        [ -e "$dir/.git" ] && { REPLY=git; return 0; }
        parent=${dir%/*}
        [ -n "$parent" ] || return 1
        dir=$parent
    done
}

# 仓库状态只有两种：有未提交改动（含未跟踪文件）是 *，没有改动是 empty。
# 查询失败返回 1，调用方只画仓库类型，不猜状态。
__bash_prompt_repo_status() {
    REPLY=''
    local kind=$1 status
    case $kind in
    git)
        command -v git >/dev/null 2>&1 || return 1
        # --no-optional-locks 避免提示符刷新 index 时抢锁；-u normal 覆盖用户把
        # 未跟踪文件藏起来的配置，未跟踪文件也算有东西。
        status=$(command git --no-optional-locks status --porcelain \
            --untracked-files=normal 2>/dev/null) || return 1
        if [ -n "$status" ]; then REPLY='*'; else REPLY=empty; fi
        ;;
    jj)
        command -v jj >/dev/null 2>&1 || return 1
        # 不加 --ignore-working-copy：jj 只有 snapshot 后才知道刚改的文件，
        # 状态才能和 `jj st` 一致。
        status=$(command jj --no-pager log --color=never --no-graph -r @ \
            --template 'if(empty, "empty", "*")' 2>/dev/null) || return 1
        case $status in
            empty) REPLY=empty ;;
            '*') REPLY='*' ;;
            *) return 1 ;;
        esac
        ;;
    *) return 1 ;;
    esac
}

# 把多个片段拼进 REPLY；空片段丢掉，分隔符默认空格。

# 去掉 \[ \] 和 ANSI 序列后的可见长度记进 REPLY；按字符数算，CJK 双宽路径
# 会比终端列宽略宽。

# cwd 完整显示，只把完整的 $HOME 路径段写成 ~；cwd_width 用于判断仓库段是否另起一行。
__bash_prompt_cwd() {
    __bash_prompt_home_path
    __bash_prompt_escape "$REPLY"
    local cwd=$REPLY
    cwd_ansi="\[$__bash_prompt_color_blue\]$cwd\[$__bash_prompt_color_reset\]"
    __bash_prompt_visible_length "$cwd_ansi"
    cwd_width=$REPLY
}

# 会话内不变的段只算一次：SSH 的 user@host、容器的 [kind] host——
# 这两样在会话开始后不再变，PROMPT_COMMAND 里因此不用每条提示符重读 /proc、重算身份。
__bash_prompt_build_static() {
    local -a parts=()
    __bash_prompt_ssh_build
    __bash_prompt_container_build
    # 容器里的 host 是实际环境；SSH 的 host 只是传输层，两者同时出现会重复身份。
    if [ -n "$__bash_prompt_container_ansi" ]; then
        parts+=("$__bash_prompt_container_ansi")
    elif [ -n "$__bash_prompt_ssh_ansi" ]; then
        parts+=("$__bash_prompt_ssh_ansi")
    fi
    __bash_prompt_join_into ' ' "${parts[@]}"
    local joined=$REPLY
    __bash_prompt_visible_length "$joined"
    __bash_prompt_static_width=$REPLY
    if [ -n "$joined" ]; then
        __bash_prompt_static="$joined "
        __bash_prompt_static_width=$(( __bash_prompt_static_width + 1 ))
    else
        __bash_prompt_static=''
    fi
    __bash_prompt_static_ready=1
}

__bash_prompt() {
    # PIPESTATUS 必须是函数最先碰到的东西：下面那句 printf 就会把管道状态冲成它自己的 0。
    local pipeline=("${PIPESTATUS[@]}")

    # 程序可能把光标改回 block。flyline 的 terminal 光标后端只让终端自己画，
    # 不代发 DECSCUSR，所以每条提示符前重发一次。
    if [ -t 1 ]; then
        printf '\e[6 q'
    fi

    [ -n "${__bash_prompt_static_ready-}" ] || __bash_prompt_build_static

    # 仓库段只看最近一层仓库根上的标记：共置仓库也只画 jj。
    local repo_kind='' repo_status='' repo_text='' repo_width=0 repo_ansi=''
    if __bash_prompt_repo_kind; then
        repo_kind=$REPLY
        if __bash_prompt_repo_status "$repo_kind"; then
            repo_status=$REPLY
        fi
        __bash_prompt_join_into ' ' "$repo_kind" "$repo_status"
        repo_text=$REPLY
        repo_ansi="\[$__bash_prompt_color_mute\]$repo_kind\[$__bash_prompt_color_reset\]"
        if [ -n "$repo_status" ]; then
            local status_color=$__bash_prompt_color_yellow
            [ "$repo_status" = empty ] && status_color=$__bash_prompt_color_green
            repo_ansi+=" \[$status_color\]$repo_status\[$__bash_prompt_color_reset\]"
        fi
        # 可见宽度 = 文本 + 前导空格；折行时前导空格省略，多留的这一列无碍。
        repo_width=$(( ${#repo_text} + 1 ))
    fi
    __bash_prompt_cwd

    local symbol_ansi="\[$__bash_prompt_color_magenta\]$__bash_prompt_symbol\[$__bash_prompt_color_reset\]"

    # 符号行的段：root → venv → 退出码 → ❯。
    # 都只读变量和内建，每条提示符重算也不会 fork；会话内不变的那几段在 static 里。
    local -a symbol_parts=()
    __bash_prompt_context
    [ -n "$REPLY" ] && symbol_parts+=("$REPLY")
    __bash_prompt_exit_status "${pipeline[@]}"
    [ -n "$REPLY" ] && symbol_parts+=("$REPLY")
    __bash_prompt_join_into ' ' "${symbol_parts[@]}" "$symbol_ansi"
    local symbol_line=$REPLY

    # 非首次提示符前空一行。
    local leading_newline=''
    [ -n "${__bash_prompt_ran_before-}" ] && leading_newline=$'\n'

    # 放不下时在仓库段前折行：cwd 不缩略，仓库段整体到下一行；折行后不再加前导空格。
    # 用 >= 留一列，避免最后一个字符正好落在终端的最后一列。
    local repo_break='' repo_prefix=''
    if [ "$repo_width" -gt 0 ]; then
        if [ $(( __bash_prompt_static_width + cwd_width + repo_width )) -ge "${COLUMNS:-80}" ]; then
            repo_break=$'\n'
        else
            repo_prefix=' '
        fi
    fi

    PS1="\[$__bash_prompt_color_reset\]${leading_newline}${__bash_prompt_static}${cwd_ansi}${repo_break}${repo_prefix}${repo_ansi}"$'\n'"${symbol_line} "
    # 不用瞬态提示符：命令提交后 flyline 的最后一次重绘沿用完整 PS1，第一行（会话段 +
    # cwd + 仓库段）和命令前的空行都留在历史里。
    unset PS1_FINAL
    __bash_prompt_ran_before=1
}

# user@host 的彩色形式写进 REPLY：root 的用户名用白色（pure 的 pure_color_username_root）。
__bash_prompt_user_at_host() {
    local user
    user=$(id -un)
    local user_color=$__bash_prompt_color_mute
    [ "$user" = root ] && user_color=$__bash_prompt_color_white
    __bash_prompt_escape "$user"
    user=$REPLY
    local host=${HOSTNAME-}
    [ -n "$host" ] || host=$(uname -n)
    __bash_prompt_escape "$host"
    REPLY="\[$user_color\]$user\[$__bash_prompt_color_mute\]@\[$__bash_prompt_color_mute\]$REPLY\[$__bash_prompt_color_reset\]"
}

__bash_prompt_ssh_build() {
    __bash_prompt_ssh_ansi=''
    [ -n "${SSH_CONNECTION-}" ] || return 0
    __bash_prompt_user_at_host
    __bash_prompt_ssh_ansi=$REPLY
}

# 容器检测：只看 Linux，全部读固定路径，不 fork。顺序是「能说出名字的先」——
# 标记文件 → systemd → cgroup → PID 1。cgroup v2 的 /proc/1/cgroup 只有一行 0::/，
# 所以 rootless docker/podman 这类只能由 PID 1 兜底，那时只有泛称 container。
__bash_prompt_container_kind() {
    local cgroup=${1:-/proc/1/cgroup} sched=${2:-/proc/1/sched}
    REPLY=''
    [ -r "$cgroup" ] || return 0

    # 运行时自己留的标记最准，也不用解析。
    [ -e /.dockerenv ] && { REPLY=docker; return 0; }
    [ -e /run/.containerenv ] && { REPLY=podman; return 0; }

    local line kind
    if [ -r /run/systemd/container ]; then
        read -r kind </run/systemd/container
        [ -n "$kind" ] && { REPLY=$kind; return 0; }
    fi

    while IFS= read -r line; do
        case $line in
            *docker*) REPLY=docker; return 0 ;;
            *podman*) REPLY=podman; return 0 ;;
            *lxc*) REPLY=lxc; return 0 ;;
            *lxd*) REPLY=lxd; return 0 ;;
        esac
    done <"$cgroup"

    # PID 1 不是 init/systemd/shepherd 就是在容器里（pure 的 pid 方法）。
    if [ -r "$sched" ] && read -r line <"$sched"; then
        case ${line%% *} in
            ''|init|systemd|shepherd) ;;
            *) REPLY=container ;;
        esac
    fi
    return 0
}

# 容器里的 [kind] host：容器里没有 SSH_CONNECTION，机器身份只能从这里看。
# 不画 user：root 由符号行的 # 表示，非 root 用户名很少改变下一步动作；
# host 是区分多个容器的唯一字段，完整保留。
__bash_prompt_container_build() {
    __bash_prompt_container_ansi=''
    __bash_prompt_container_kind
    local kind=$REPLY
    [ -n "$kind" ] || return 0
    local host=${HOSTNAME-}
    [ -n "$host" ] || host=$(uname -n)
    __bash_prompt_escape "$host"
    __bash_prompt_container_ansi="\[$__bash_prompt_color_mute\][$kind]\[$__bash_prompt_color_reset\] \[$__bash_prompt_color_mute\]$REPLY\[$__bash_prompt_color_reset\]"
}

# 符号行上的环境上下文：root 前缀 # → Python venv。
# 全是变量判断，不 fork。
__bash_prompt_context() {
    local -a parts=()
    [ "$EUID" -eq 0 ] && parts+=("\[$__bash_prompt_color_red\]$__bash_prompt_symbol_root\[$__bash_prompt_color_reset\]")
    # pure 的取值顺序：VIRTUAL_ENV_PROMPT（可能自带括号）→ VIRTUAL_ENV → CONDA_DEFAULT_ENV，
    # 后两者只取末段。venv 自带的前缀在 conf.d/prompt.sh 里关掉了。
    local venv=${VIRTUAL_ENV_PROMPT:-}
    if [ -z "$venv" ]; then
        local path=${VIRTUAL_ENV:-${CONDA_DEFAULT_ENV:-}}
        [ -n "$path" ] && venv=${path##*/}
    fi
    if [ -n "$venv" ]; then
        __bash_prompt_escape "$venv"
        parts+=("\[$__bash_prompt_color_mute\]$REPLY\[$__bash_prompt_color_reset\]")
    fi
    __bash_prompt_join_into ' ' "${parts[@]}"
}

# 128+N 换信号名（pure 的 pure_convert_exit_status_to_signal），Linux 的 1..31 号。
__bash_prompt_signal_names=(HUP INT QUIT ILL TRAP ABRT BUS FPE KILL USR1 SEGV USR2 PIPE ALRM TERM STKFLT CHLD CONT STOP TSTP TTIN TTOU URG XCPU XFSZ VTALRM PROF WINCH IO PWR SYS)

# 上一条命令失败时列出整条管道的退出码：只有最后一个状态非 0 才显示。
# ✗ 是失败标志，| 只分隔管道的各个阶段。SIGINT（130）用黄色——那是主动中断；
# 其它失败用红色。
__bash_prompt_exit_status() {
    REPLY=''
    local -a codes=("$@")
    local last_status=${codes[-1]:-0}
    [ "$last_status" -ne 0 ] || return 0

    local color=$__bash_prompt_color_red
    [ "$last_status" -eq 130 ] && color=$__bash_prompt_color_yellow

    local text='' code index
    for code in "${codes[@]}"; do
        index=$(( code - 129 ))
        if [ "$index" -ge 0 ] && [ "$index" -lt ${#__bash_prompt_signal_names[@]} ]; then
            code="SIG${__bash_prompt_signal_names[index]}"
        fi
        text+="${text:+$__bash_prompt_symbol_pipestatus}$code"
    done
    REPLY="\[$color\]$__bash_prompt_symbol_exit_status $text\[$__bash_prompt_color_reset\]"
}
