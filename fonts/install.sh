#!/usr/bin/env bash
# Maple Mono NL NF CN 字体安装：mise 的 github backend 只下载/解包 zip，
# 这里把 ttf 落到用户字体目录并刷新 fontconfig 缓存。
#
# 调用方：conf.d/tools.toml 的 github:subframe7536/maple-font postinstall。
# postinstall 提供 MISE_TOOL_INSTALL_PATH / MISE_TOOL_VERSION；也可手动运行，
# 此时用 mise where 查安装目录。

set -euo pipefail

script_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$script_dir/../tasks/lib/log.sh"

TOOL="github:subframe7536/maple-font"
FONT_GLOB="MapleMonoNL-NF-CN-*.ttf"
DATA_HOME="${XDG_DATA_HOME:-$HOME/.local/share}"
FONT_DIR="$DATA_HOME/fonts"
MARKER="$FONT_DIR/.maplemono-version"

command -v fc-cache &>/dev/null || {
  err "缺少 fc-cache (fontconfig)"
  err "  → sudo pacman -S --needed fontconfig"
  exit 1
}

install_dir="${MISE_TOOL_INSTALL_PATH:-}"
if [[ -z "$install_dir" || ! -d "$install_dir" ]]; then
  install_dir="$(mise where "$TOOL" 2>/dev/null || true)"
fi
if [[ -z "$install_dir" || ! -d "$install_dir" ]]; then
  err "找不到 Maple Mono 安装目录 (mise where $TOOL 无输出)"
  err "  → mise install"
  exit 1
fi
install_dir="$(readlink -f "$install_dir")"

version="${MISE_TOOL_VERSION:-}"
if [[ -z "$version" ]]; then
  version="$(basename "$install_dir")"
fi

mapfile -t found < <(find "$install_dir" -name "$FONT_GLOB" -print)
if [[ ${#found[@]} -eq 0 ]]; then
  err "安装目录中没有 $FONT_GLOB: $install_dir"
  exit 1
fi

mapfile -t installed < <(compgen -G "$FONT_DIR/$FONT_GLOB" || true)
if [[ -f "$MARKER" ]] && [[ "$(cat "$MARKER")" == "$version" ]] \
   && [[ ${#installed[@]} -eq ${#found[@]} ]]; then
  info "字体已是最新 ($version)，跳过"
  exit 0
fi

# marker 是完成标记：改动前先删掉，中途失败时下次不会误判为已最新。
rm -f "$MARKER"
mkdir -p "$FONT_DIR"
rm -f "$FONT_DIR"/$FONT_GLOB

# 字体目录与 mise 安装目录通常同文件系统：硬链接避免再占一份 300+ MB；
# 跨文件系统或文件系统不支持硬链接时退回复制（先清掉可能已建的部分链接）。
if ! cp -l "${found[@]}" "$FONT_DIR/" 2>/dev/null; then
  rm -f "$FONT_DIR"/$FONT_GLOB
  cp "${found[@]}" "$FONT_DIR/"
fi

fc-cache -f "$FONT_DIR" >/dev/null
printf '%s\n' "$version" > "$MARKER"
ok "已安装 Maple Mono NL NF CN $version (${#found[@]} 个文件)"
