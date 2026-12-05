#!/usr/bin/env bash
# Zrythm 桌面项：从 mise 装的 AppImage 里抽出 .desktop / 图标 / MIME 定义并落地。
#
# 两个调用方：
#   - tasks/setup-zrythm（mise run setup-zrythm -- desktop）
#   - mise 的 tool-level postinstall 钩子（conf.d/tools.toml 的 github:zrythm/zrythm）
#     真正安装 / 升级后自动跑。
#
# mise 的 github backend 只把 AppImage 放进 bin 目录建 shim，不碰内部的 share/；
# 这个 AppImage 的 runtime 也没有 --appimage-install（见 --appimage-help）。
# 桌面项的 Exec 指向 ~/.local/bin/scripts/zrythm → mise shim，版本目录变化本身不需要
# 重生成；这里刷新的是上游 .desktop / 图标 / MIME 的变化，以及本地文件漂移。

set -euo pipefail

script_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$script_dir/../tasks/lib/log.sh"

TOOL="github:zrythm/zrythm"
APP_ID="org.zrythm.Zrythm"
DATA_HOME="${XDG_DATA_HOME:-$HOME/.local/share}"
APPLICATIONS_DIR="$DATA_HOME/applications"
ICON_DIR="$DATA_HOME/icons/hicolor/scalable/apps"
MIME_DIR="$DATA_HOME/mime"
# 桌面项的启动命令：与终端里敲 zrythm 同路径；缩放比例由该脚本里的 QT_SCALE_FACTOR 决定。
LAUNCHER="$HOME/.local/bin/scripts/zrythm"

command -v mise &>/dev/null || { err "mise 没装"; exit 1; }
if [ ! -x "$LAUNCHER" ]; then
  err "启动包装脚本缺失: $LAUNCHER"
  err "  → mise bootstrap dotfiles apply"
  exit 1
fi

# postinstall 钩子里 mise 给出刚装好的版本目录；独立运行时退回 mise where
install_dir="${MISE_TOOL_INSTALL_PATH:-}"
if [ ! -x "$install_dir/zrythm" ]; then
  install_dir="$(mise where "$TOOL" 2>/dev/null || true)"
fi
if [ -z "$install_dir" ] || [ ! -x "$install_dir/zrythm" ]; then
  err "找不到 Zrythm 的 AppImage（mise where $TOOL 无输出）"
  err "  → mise install"
  exit 1
fi
appimage="$install_dir/zrythm"

# 从 AppImage 里提取 share/ 下的桌面项、图标与 MIME 定义
# （AppImage 运行时的 --appimage-extract 只吃一个 glob，这里一次抽走整个 share/）
tmp="$(mktemp -d)"
# 双引号里立即展开：EXIT trap 执行时局部变量已经没了
trap "rm -rf '$tmp'" EXIT
if ! ( cd "$tmp" && "$appimage" --appimage-extract 'share/*' ) >/dev/null; then
  err "从 AppImage 提取资源失败: $appimage"
  exit 1
fi

src_root="$tmp/squashfs-root/share"
desktop_src="$src_root/applications/$APP_ID.desktop"
icon_src="$src_root/icons/hicolor/scalable/apps/$APP_ID.svg"
mime_src="$src_root/mime/packages/$APP_ID-mime.xml"
for f in "$desktop_src" "$icon_src" "$mime_src"; do
  if [ ! -f "$f" ]; then
    err "AppImage 内缺少 ${f#"$src_root"/}"
    exit 1
  fi
done

# 桌面项：沿用上游字段，只把 Exec 换成包装脚本的绝对路径
# （只替换命令本身，保留上游的字段码 %f / %U）
desktop_out="$tmp/$APP_ID.desktop"
sed -E "s|^Exec=[^ ]+|Exec=$LAUNCHER|" "$desktop_src" > "$desktop_out"

if command -v desktop-file-validate &>/dev/null; then
  if ! desktop-file-validate "$desktop_out"; then
    warn "desktop-file-validate 报了问题（多半来自上游字段），继续写入"
  fi
fi

# 内容一致就跳过写入
changed=0
install_if_changed() {  # <源文件> <目标文件>
  local src="$1" dst="$2"
  if [ -f "$dst" ] && cmp -s "$src" "$dst"; then
    return 0
  fi
  mkdir -p "$(dirname "$dst")"
  install -m 644 "$src" "$dst"
  changed=1
}

install_if_changed "$desktop_out" "$APPLICATIONS_DIR/$APP_ID.desktop"
install_if_changed "$icon_src" "$ICON_DIR/$APP_ID.svg"
install_if_changed "$mime_src" "$MIME_DIR/packages/$APP_ID-mime.xml"

# 刷新两张缓存：菜单索引让启动器看到新项，MIME 类型库让 .zpj 关联到 Zrythm
if command -v update-desktop-database &>/dev/null; then
  update-desktop-database "$APPLICATIONS_DIR" >/dev/null 2>&1 || warn "update-desktop-database 失败"
else
  warn "没有 update-desktop-database，跳过菜单索引刷新"
fi
if command -v update-mime-database &>/dev/null; then
  update-mime-database "$MIME_DIR" >/dev/null 2>&1 || warn "update-mime-database 失败"
else
  warn "没有 update-mime-database，跳过 MIME 类型注册"
fi

if [ "$changed" -eq 0 ]; then
  info "桌面项已是最新: $APPLICATIONS_DIR/$APP_ID.desktop"
else
  ok "桌面项已写入: $APPLICATIONS_DIR/$APP_ID.desktop"
fi
