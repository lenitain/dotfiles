#!/usr/bin/env bash
# post-install 脚本共用：定位 mise 装好的工具目录与版本号。
#
# 调用方：post-install/*/install.sh。postinstall 钩子里 mise 给出刚装好的
# 版本目录 (MISE_TOOL_INSTALL_PATH) 与版本号 (MISE_TOOL_VERSION)；脱离 postinstall
# 手动运行时，改问 mise where 查当前版本。
#
# 本文件会被 source, 调用方需自行 set -euo pipefail。

# 打印工具的安装目录 (绝对路径)；找不到时返回 1，不输出。
#
#   $1  mise 工具 id, 如 github:subframe7536/maple-font
#   $2  可选。安装目录里必须存在的相对路径 (如 wanxiang.schema.yaml)。
#       给了它, MISE_TOOL_INSTALL_PATH 不含该路径时回退到 mise where;
#       两个来源都不满足则返回 1。
tool_install_dir() {
  local tool="$1" probe="${2:-}"
  resolve_tool_dir "$tool" "$probe" probe_present
}

# 同 tool_install_dir, 但 $2 指定的文件还必须可执行 (工具的可执行文件)。
#
#   $1  mise 工具 id
#   $2  可执行文件在安装目录里的相对路径, 如 zrythm
tool_install_exe() {
  local tool="$1" exe="$2"
  resolve_tool_dir "$tool" "$exe" probe_executable
}

# 打印工具版本号：优先 MISE_TOOL_VERSION，否则取安装目录名。
#
#   $1  安装目录
tool_version() {
  local version="${MISE_TOOL_VERSION:-}"
  [[ -n "$version" ]] || version="$(basename "$1")"
  printf '%s\n' "$version"
}

# 在 MISE_TOOL_INSTALL_PATH 与 mise where 两个来源里挑出真正的安装目录。
#
#   $1  mise 工具 id
#   $2  安装目录里必须存在的相对路径 (可空)
#   $3  probe 判定函数名, 形如 probe_present / probe_executable
resolve_tool_dir() {
  local tool="$1" probe="$2" judge="$3" dir
  dir="${MISE_TOOL_INSTALL_PATH:-}"
  if ! tool_dir_ok "$dir" "$probe" "$judge"; then
    dir="$(mise where "$tool" 2>/dev/null || true)"
  fi
  tool_dir_ok "$dir" "$probe" "$judge" || return 1
  readlink -f -- "$dir"
}

# 目录是否是该工具的安装目录：存在, 且通过 probe 判定。
tool_dir_ok() {
  local dir="$1" probe="$2" judge="$3"
  [[ -n "$dir" && -d "$dir" ]] || return 1
  "$judge" "$dir" "$probe" || return 1
  return 0
}

# probe 判定：文件存在即可 (probe 为空时无条件成立)。
probe_present() {
  local dir="$1" probe="$2"
  [[ -z "$probe" || -e "$dir/$probe" ]]
}

# probe 判定：文件存在且可执行。
probe_executable() {
  local dir="$1" probe="$2"
  [[ -x "$dir/$probe" ]]
}
