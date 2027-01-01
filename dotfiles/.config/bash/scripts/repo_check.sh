#!/usr/bin/env bash
# 仓库段自检：jj / git 检测、empty 与 * 状态、共置 / 嵌套 / 符号链接 / worktree /
# bare / 折行。改 prompt/ps1.sh 的仓库检测、状态查询或折行逻辑后跑一遍
# （见 README 的「验证」）；退出码 0 才算过。git 与 jj 场景用真实仓库，
# 缺少对应命令时跳过；查询失败的场景用伪造的仓库标记。

# shellcheck source=/dev/null
. "${BASH_SOURCE[0]%/*}/../prompt/ps1.sh"

fail=0
report() { printf 'repo_check: %s\n' "$1" >&2; fail=1; }

strip_ansi() { sed $'s/\x1b\\[[0-9;]*m//g; s/\\\\\\[//g; s/\\\\\\]//g'; }

# 在目录里重建 PS1 并展开成可见文本。静态段（SSH/容器）替换成空，
# 结果只取决于 cwd 与仓库段。
visible_prompt() {  # dir columns
    local dir=$1 columns=${2:-200} out
    out=$(cd "$dir" || exit 1
        unset SSH_CONNECTION __bash_prompt_ran_before
        __bash_prompt_build_static() {
            __bash_prompt_static=''
            __bash_prompt_static_width=0
            __bash_prompt_static_ready=1
        }
        COLUMNS=$columns
        __bash_prompt >/dev/null
        printf '%s' "${PS1@P}")
    printf '%s' "$out" | strip_ansi
}

expect_first_line() {  # want dir label
    local want=$1 dir=$2 label=$3 got
    got=$(visible_prompt "$dir")
    got=${got%%$'\n'*}
    [ "$got" = "$want" ] || report "$label 期望 [$want] 实际 [$got]"
}

# 状态 token 的颜色：empty 绿色，* 黄色。
expect_status_color() {  # dir status color label
    local dir=$1 status=$2 color=$3 label=$4 raw
    raw=$(cd "$dir" || exit 1
        unset SSH_CONNECTION __bash_prompt_ran_before
        __bash_prompt_build_static() {
            __bash_prompt_static=''
            __bash_prompt_static_width=0
            __bash_prompt_static_ready=1
        }
        COLUMNS=200
        __bash_prompt >/dev/null
        printf '%s' "$PS1")
    case $raw in
        *"$color\\]$status"*) ;;
        *) report "$label 期望 [$status] 用颜色 [$color]，实际 [$raw]" ;;
    esac
}

tmp=$(mktemp -d) || { printf 'repo_check: mktemp 失败\n' >&2; exit 1; }
trap 'rm -rf "$tmp"' EXIT

# 隔离用户配置：jj 会把 per-repo 配置写进 XDG_CONFIG_HOME；git 不读全局配置，
# 场景只依赖默认行为。
export GIT_CONFIG_GLOBAL=/dev/null
export XDG_CONFIG_HOME=$tmp/xdg
mkdir -p "$XDG_CONFIG_HOME/jj" || exit 1
printf '[user]\nname = "repo-check"\nemail = "repo-check@example.com"\n' \
    > "$XDG_CONFIG_HOME/jj/config.toml" || exit 1

# 仓库外：不显示仓库段。
mkdir -p "$tmp/outside"
expect_first_line "$tmp/outside" "$tmp/outside" "仓库外"

# 只有仓库标记、不是有效仓库：状态查询失败，只显示仓库类型，不猜状态。
mkdir -p "$tmp/fake-git/.git" "$tmp/fake-jj/.jj"
expect_first_line "$tmp/fake-git git" "$tmp/fake-git" "无效 .git 只显示类型"
expect_first_line "$tmp/fake-jj jj" "$tmp/fake-jj" "无效 .jj 只显示类型"

# 最近一层仓库根生效：内层的 jj 标记压过外层的 git 标记。
mkdir -p "$tmp/outer/.git" "$tmp/outer/inner/.jj"
expect_first_line "$tmp/outer/inner jj" "$tmp/outer/inner" "最近一层仓库根生效"

# bare 仓库根上只有 HEAD/objects，没有 .git 标记：不显示仓库段。
mkdir -p "$tmp/bare.git"
expect_first_line "$tmp/bare.git" "$tmp/bare.git" "bare 仓库"

if command -v git >/dev/null 2>&1; then
    git_dir=$tmp/git
    mkdir -p "$git_dir" "$git_dir/a/b"
    git init --quiet --initial-branch=main "$git_dir" || report "git init 失败"
    git -C "$git_dir" config user.email repo-check@example.com
    git -C "$git_dir" config user.name repo-check

    # 未提交仓库没有改动是 empty；未跟踪文件算有东西。
    expect_first_line "$git_dir git empty" "$git_dir" "git 空仓库"
    expect_status_color "$git_dir" empty "$__bash_prompt_color_green" "git 空仓库状态颜色"
    printf 'a\n' > "$git_dir/a.txt"
    expect_first_line "$git_dir git *" "$git_dir" "git 未跟踪文件"
    expect_status_color "$git_dir" '*' "$__bash_prompt_color_yellow" "git 改动状态颜色"

    # 提交后干净；已跟踪修改与已暂存修改都算有东西。
    git -C "$git_dir" add a.txt && git -C "$git_dir" commit --quiet -m init ||
        report "git commit 失败"
    expect_first_line "$git_dir git empty" "$git_dir" "git 干净"
    expect_first_line "$git_dir/a/b git empty" "$git_dir/a/b" "git 仓库子目录"
    printf 'b\n' >> "$git_dir/a.txt"
    expect_first_line "$git_dir git *" "$git_dir" "git 已跟踪修改"
    git -C "$git_dir" add a.txt
    expect_first_line "$git_dir git *" "$git_dir" "git 已暂存修改"
    git -C "$git_dir" reset --quiet --hard HEAD

    # worktree：.git 是文件，按存在判定并能查状态。
    git -C "$git_dir" worktree add --quiet "$tmp/git-wt" -b wt ||
        report "git worktree 失败"
    expect_first_line "$tmp/git-wt git empty" "$tmp/git-wt" "git worktree (.git 文件)"

    # 符号链接子目录：按物理路径找到仓库标记，cwd 仍显示逻辑路径。
    ln -s "$git_dir/a/b" "$tmp/git-link"
    expect_first_line "$tmp/git-link git empty" "$tmp/git-link" "符号链接子目录"

    # 折行宽度按完整仓库段（类型 + 状态）计算。
    path_len=${#git_dir}
    out=$(visible_prompt "$git_dir" "$((path_len + 10))")
    first=${out%%$'\n'*}
    rest=${out#*$'\n'}
    [ "$first" = "$git_dir" ] ||
        report "折行（恰好放不下）第一行期望 [$git_dir] 实际 [$first]"
    case $rest in
        'git empty'$'\n'*) ;;
        *) report "折行后仓库段期望单独一行 git empty，实际 [$rest]" ;;
    esac
    out=$(visible_prompt "$git_dir" "$((path_len + 11))")
    first=${out%%$'\n'*}
    [ "$first" = "$git_dir git empty" ] ||
        report "折行（放得下）第一行期望 [$git_dir git empty] 实际 [$first]"
else
    printf 'repo_check: 跳过 git 场景（没有 git）\n'
fi

if command -v jj >/dev/null 2>&1; then
    jj_dir=$tmp/jj
    mkdir -p "$jj_dir"
    (cd "$jj_dir" && jj git init --quiet --no-colocate . >/dev/null 2>&1) ||
        report "jj git init 失败"
    # 空工作副本；之后不跑 jj 直接改文件，提示符自己 snapshot 后显示 *。
    expect_first_line "$jj_dir jj empty" "$jj_dir" "jj 空工作副本"
    expect_status_color "$jj_dir" empty "$__bash_prompt_color_green" "jj 空工作副本状态颜色"
    printf 'a\n' > "$jj_dir/a.txt"
    expect_first_line "$jj_dir jj *" "$jj_dir" "jj 未 snapshot 的改动"
    expect_status_color "$jj_dir" '*' "$__bash_prompt_color_yellow" "jj 改动状态颜色"
    (cd "$jj_dir" && jj commit -m init >/dev/null 2>&1) || report "jj commit 失败"
    expect_first_line "$jj_dir jj empty" "$jj_dir" "jj 提交后空工作副本"

    # 共置仓库：只画 jj，状态照常。
    colocated=$tmp/colocated
    mkdir -p "$colocated"
    (cd "$colocated" && jj git init --quiet --colocate . >/dev/null 2>&1) ||
        report "jj git init --colocate 失败"
    expect_first_line "$colocated jj empty" "$colocated" "共置仓库只画 jj"
    printf 'x\n' > "$colocated/x"
    expect_first_line "$colocated jj *" "$colocated" "共置仓库状态"

    # jj 仓库嵌在 git 工作树里：内层画 jj，不带外层的 git。
    if command -v git >/dev/null 2>&1; then
        nested=$tmp/nested
        mkdir -p "$nested/inner"
        git init --quiet --initial-branch=main "$nested" || report "外层 git init 失败"
        (cd "$nested/inner" && jj git init --quiet --no-colocate . >/dev/null 2>&1) ||
            report "内层 jj git init 失败"
        expect_first_line "$nested/inner jj empty" "$nested/inner" "jj 仓库嵌在 git 工作树里"
    fi
else
    printf 'repo_check: 跳过 jj 场景（没有 jj）\n'
fi

[ "$fail" = 0 ] && printf 'repo_check: ok\n'
exit "$fail"
