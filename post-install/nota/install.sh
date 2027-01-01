#!/usr/bin/env bash
# Nota 桌面集成：mise 的 github backend 把 AppImage 作为单文件装进安装目录，
# 这里写 desktop 文件与 hicolor 图标，让 Nota 出现在应用启动器里。
#
# 调用方：conf.d/tools.toml 的 github:nota-daw/nota postinstall。
# postinstall 提供 MISE_TOOL_INSTALL_PATH / MISE_TOOL_VERSION；也可手动运行，
# 此时用 mise where 查安装目录。
#
# 图标从 AppImage 自身解出（--appimage-extract，不走 FUSE）：版本与安装的
# AppImage 一致，也不依赖网络。desktop 文件的名字、Icon 名与 StartupWMClass
# 照抄上游 scripts/package-linux.sh 生成的那一份，Exec 换成 AppImage 的路径。

set -euo pipefail

script_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$script_dir/../../lib/log.sh"
source "$script_dir/../../lib/mise-tool.sh"

TOOL="github:nota-daw/nota"
BIN="nota-daw"
APP_ID="io.github.nota_daw.Nota"
ICON_NAME="notadaw"
DATA_HOME="${XDG_DATA_HOME:-$HOME/.local/share}"
DESKTOP_DIR="$DATA_HOME/applications"
DESKTOP_FILE="$DESKTOP_DIR/$APP_ID.desktop"
ICON_FILE="$DATA_HOME/icons/hicolor/256x256/apps/$ICON_NAME.png"
MARKER="$DESKTOP_DIR/.nota-daw-version"

install_dir="$(tool_install_dir "$TOOL" "$BIN")" || {
  err "找不到 Nota 安装目录 (mise where $TOOL 无输出)"
  err "  → mise install $TOOL"
  exit 1
}
version="$(tool_version "$install_dir")"
appimage="$install_dir/$BIN"

if [[ -f "$MARKER" ]] && [[ "$(cat "$MARKER")" == "$version" ]] \
   && [[ -f "$DESKTOP_FILE" ]] && [[ -f "$ICON_FILE" ]]; then
  info "Nota 桌面集成已是最新 ($version)，跳过"
  exit 0
fi

# marker 是完成标记：改动前先删掉，中途失败时下次不会误判为已最新。
rm -f "$MARKER"

# 图标只解 AppImage 里的那一个文件，到临时目录；解出来在
# squashfs-root/usr/share/icons/hicolor/256x256/apps/notadaw.png。
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
if ! (cd "$tmp" && "$appimage" --appimage-extract "usr/share/icons/hicolor/256x256/apps/$ICON_NAME.png" >/dev/null); then
  err "从 AppImage 解出 $ICON_NAME.png 失败: $appimage"
  exit 1
fi
install -Dpm 0644 \
  "$tmp/squashfs-root/usr/share/icons/hicolor/256x256/apps/$ICON_NAME.png" \
  "$ICON_FILE"

mkdir -p "$DESKTOP_DIR"
cat > "$DESKTOP_FILE" <<DESK
[Desktop Entry]
Type=Application
Name=Nota
Comment=Nota digital audio workstation
Exec=$appimage
Icon=$ICON_NAME
StartupWMClass=$APP_ID
Categories=AudioVideo;Audio;
Terminal=false
DESK

if command -v update-desktop-database &>/dev/null; then
  update-desktop-database "$DESKTOP_DIR" >/dev/null || warn "update-desktop-database 失败"
fi

printf '%s\n' "$version" > "$MARKER"
ok "Nota 桌面集成已安装 ($version)"
