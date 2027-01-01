#!/usr/bin/env bash
# 仓库段自检：最近一层仓库根上的标记决定显示 jj / git（共置仓库按 jj）。
# 改 prompt/ps1.sh 的仓库检测或折行逻辑后跑一遍（见 README 的「验证」）；
# 退出码 0 才算过。纯文件系统场景，不需要 jj 或 git。

# shellcheck source=/dev/null
. "${BASH_SOURCE[0]%/*}/../prompt/ps1.sh"

fail=0
report() { printf 'repo_check: %s\n' "$1" >&2; fail=1; }

strip_ansi() { sed $'s/\x1b\\[[0-9;]*m//g; s/\\\\\\[//g; s/\\\\\\]//g'; }

# 在目录里重建 PS1 并展开成可见文本。静态段（zmx/SSH/容器）替换成空，
# 结果只取决于 cwd 与仓库段。
visible_prompt() {  # dir columns
    local dir=$1 columns=${2:-200} out
    out=$(cd "$dir" || exit 1
        unset SSH_CONNECTION ZMX_SESSION __bash_prompt_ran_before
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

tmp=$(mktemp -d) || { printf 'repo_check: mktemp 失败\n' >&2; exit 1; }
trap 'rm -rf "$tmp"' EXIT

# 仓库外：不显示仓库段。
mkdir -p "$tmp/outside"
expect_first_line "$tmp/outside" "$tmp/outside" "仓库外"

# git 仓库：含子目录，逐级向上找到 .git。
mkdir -p "$tmp/git/.git" "$tmp/git/a/b"
expect_first_line "$tmp/git git" "$tmp/git" "git 仓库"
expect_first_line "$tmp/git/a/b git" "$tmp/git/a/b" "git 仓库子目录"

# .git 是文件（worktree / submodule）：按存在判定，照样画 git。
mkdir -p "$tmp/gitfile"
printf 'gitdir: /tmp/nowhere\n' > "$tmp/gitfile/.git"
expect_first_line "$tmp/gitfile git" "$tmp/gitfile" ".git 文件"

# jj 仓库。
mkdir -p "$tmp/jj/.jj"
expect_first_line "$tmp/jj jj" "$tmp/jj" "jj 仓库"

# 共置仓库：.jj 优先，只画 jj。
mkdir -p "$tmp/both/.jj" "$tmp/both/.git"
expect_first_line "$tmp/both jj" "$tmp/both" "共置仓库只画 jj"

# 最近一层根生效：git 工作树里嵌一个 jj 仓库，内层画 jj，不画外层的 git。
mkdir -p "$tmp/outer/.git" "$tmp/outer/inner/.jj"
expect_first_line "$tmp/outer/inner jj" "$tmp/outer/inner" "jj 仓库嵌在 git 工作树里"

# 符号链接子目录：按物理路径找到仓库标记，cwd 仍显示逻辑路径。
mkdir -p "$tmp/repo/.git" "$tmp/repo/sub"
ln -s "$tmp/repo/sub" "$tmp/link"
expect_first_line "$tmp/link git" "$tmp/link" "符号链接子目录"

# bare 仓库根上只有 HEAD/objects，没有 .git 标记：不显示仓库段。
mkdir -p "$tmp/bare.git"
expect_first_line "$tmp/bare.git" "$tmp/bare.git" "bare 仓库"

# 折行：第一行放不下时仓库段整体到下一行，且前面不留空格。
out=$(visible_prompt "$tmp/jj" 5)
first=${out%%$'\n'*}
rest=${out#*$'\n'}
[ "$first" = "$tmp/jj" ] || report "折行后第一行期望 [$tmp/jj] 实际 [$first]"
case $rest in
    jj$'\n'*) ;;
    *) report "折行后仓库段期望单独一行 jj，实际 [$rest]" ;;
esac

[ "$fail" = 0 ] && printf 'repo_check: ok\n'
exit "$fail"
