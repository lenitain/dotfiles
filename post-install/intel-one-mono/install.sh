#!/usr/bin/env bash
# Intel One Mono 字体安装：mise 的 github backend 只下载/解包 zip，
# 这里把 ttf 落到用户字体目录并刷新 fontconfig 缓存。
#
# 调用方：conf.d/tools.toml 的 github:intel/intel-one-mono postinstall。
# postinstall 提供 MISE_TOOL_INSTALL_PATH / MISE_TOOL_VERSION；也可手动运行，
# 此时用 mise where 查安装目录。
#
# 与 maple-font 的分工：Intel One Mono 只管西文（0.614em 一格），
# 中文和 Nerd 图标由 Maple Mono NL NF CN 兜底，两者共同构成 2:1 混排。

set -euo pipefail

script_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$script_dir/../../lib/log.sh"
source "$script_dir/../../lib/mise-tool.sh"

TOOL="github:intel/intel-one-mono"
FONT_GLOB="IntelOneMono-*.ttf"
DATA_HOME="${XDG_DATA_HOME:-$HOME/.local/share}"
FONT_DIR="$DATA_HOME/fonts/intel-one-mono"
MARKER="$FONT_DIR/.intel-one-mono-version"

command -v fc-cache &>/dev/null || {
  err "缺少 fc-cache (fontconfig)"
  err "  → sudo pacman -S --needed fontconfig"
  exit 1
}

install_dir="$(tool_install_dir "$TOOL")" || {
  err "找不到 Intel One Mono 安装目录 (mise where $TOOL 无输出)"
  err "  → mise install"
  exit 1
}

version="$(tool_version "$install_dir")"

# 上游 zip 解包后字体在 intel-one-mono-ttf/ 子目录里，mise 不保证扁平化，
# 所以用 find 递归找而不是 glob。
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

# 字体目录与 mise 安装目录通常同文件系统：硬链接避免再占一份；
# 跨文件系统或文件系统不支持硬链接时退回复制（先清掉可能已建的部分链接）。
if ! cp -l "${found[@]}" "$FONT_DIR/" 2>/dev/null; then
  rm -f "$FONT_DIR"/$FONT_GLOB
  cp "${found[@]}" "$FONT_DIR/"
fi

# 许可证随字体一起分发（OFL 要求保留版权与授权声明）。
# release zip 只含 ttf，不含许可证；仓库根目录才有 OFL.txt。
# raw.githubusercontent.com 在部分网络下不可达，优先走 gh api（同 token 通道），
# 再退回 curl raw。
if [[ -f "$install_dir/OFL.txt" ]]; then
  cp -f "$install_dir/OFL.txt" "$FONT_DIR/OFL.txt"
elif command -v gh &>/dev/null && gh api \
     "repos/intel/intel-one-mono/contents/OFL.txt?ref=$version" --jq '.content' 2>/dev/null \
     | base64 -d > "$FONT_DIR/OFL.txt" 2>/dev/null && [[ -s "$FONT_DIR/OFL.txt" ]]; then
  :
elif curl -fsSL --retry 2 --max-time 30 \
     "https://raw.githubusercontent.com/intel/intel-one-mono/$version/OFL.txt" \
     -o "$FONT_DIR/OFL.txt" 2>/dev/null && [[ -s "$FONT_DIR/OFL.txt" ]]; then
  :
else
  rm -f "$FONT_DIR/OFL.txt"
  warn "未能获取 OFL.txt（字体仍已安装）"
fi

fc-cache -f "$FONT_DIR" >/dev/null
printf '%s\n' "$version" > "$MARKER"
ok "已安装 Intel One Mono $version (${#found[@]} 个文件)"
