#!/usr/bin/env bash
# 万象拼音部署：mise 的 github backend 只下载/解包 zip，这里把方案落到
# fcitx5 的 RIME 目录、重建缓存，并确保 profile 里注册了 rime。
#
# 调用方：conf.d/tools.toml 的 github:amzxyz/rime-wanxiang postinstall。
# postinstall 提供 MISE_TOOL_INSTALL_PATH / MISE_TOOL_VERSION；也可手动运行，
# 此时用 mise where 查安装目录。

set -euo pipefail

script_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$script_dir/../tasks/lib/log.sh"

TOOL="github:amzxyz/rime-wanxiang"
RIME_DIR="${XDG_DATA_HOME:-$HOME/.local/share}/fcitx5/rime"
MARKER="$RIME_DIR/.wanxiang-version"

# ── 定位 mise 装好的方案文件 ──
install_dir="${MISE_TOOL_INSTALL_PATH:-}"
if [[ -z "$install_dir" || ! -f "$install_dir/wanxiang.schema.yaml" ]]; then
  install_dir="$(mise where "$TOOL" 2>/dev/null || true)"
fi
if [[ -z "$install_dir" || ! -f "$install_dir/wanxiang.schema.yaml" ]]; then
  err "找不到万象拼音安装目录 (mise where $TOOL 无输出)"
  err "  → mise install $TOOL"
  exit 1
fi
install_dir="$(readlink -f "$install_dir")"

version="${MISE_TOOL_VERSION:-}"
if [[ -z "$version" ]]; then
  version="$(basename "$install_dir")"
fi

# ── 已部署则跳过 ──
# 旧版 task 写的是 release tag (v18.2.1)，mise 的 MISE_TOOL_VERSION 不带前缀；
# 比较时统一去掉 v，迁移后不会因为格式差异白重建一次。
deployed="$(cat "$MARKER" 2>/dev/null || true)"
if [[ -n "$deployed" && "${deployed#v}" == "${version#v}" ]]; then
  info "万象拼音已是最新 ($version)，跳过"
  exit 0
fi

# ── 构建依赖 ──
command -v rime_deployer &>/dev/null || {
  err "缺少 rime_deployer (librime)"
  err "  → sudo pacman -S --needed librime"
  exit 1
}

# ── 1. 复制方案 YAML (整包复制, 不再用白名单) ──
# 白名单会随上游 zip 布局漂移: v18.0.15 起漏了 custom_phrase.dict.yaml /
# wanxiang_abbrev* / wanxiang_phrase*, 导致 fcitx5 每次启动报 custom_phrase
# 表加载失败。这里全量复制顶层 *.yaml, 只跳过 Windows 专用的 weasel.yaml;
# custom/ 里的 .custom.yaml 是用户按需复制到本目录的键位/模糊音补丁, 不自动铺。
mkdir -p "$RIME_DIR"
yaml_count=0
for f in "$install_dir"/*.yaml; do
  [[ -e "$f" ]] || continue
  case "$(basename "$f")" in
    weasel.yaml) continue ;;
  esac
  cp "$f" "$RIME_DIR/"
  yaml_count=$((yaml_count + 1))
done
echo "  方案 YAML 已复制 ($yaml_count 个)"

# ── 2. 复制词库 ──
if [[ -d "$install_dir/dicts" ]]; then
  mkdir -p "$RIME_DIR/dicts"
  dict_count=0
  for f in "$install_dir/dicts/"*.yaml; do
    [[ -e "$f" ]] || continue
    cp "$f" "$RIME_DIR/dicts/"
    dict_count=$((dict_count + 1))
  done
  echo "  词库: $dict_count 个文件"
fi

# ── 3. 复制 OpenCC 数据 (emoji / 简繁转换开关引用 opencc/wanxiang_*.json) ──
if [[ -d "$install_dir/opencc" ]]; then
  mkdir -p "$RIME_DIR/opencc"
  cp -R "$install_dir/opencc/." "$RIME_DIR/opencc/"
  echo "  OpenCC: $(find "$RIME_DIR/opencc" -type f | wc -l) 个文件"
fi

# ── 4. 复制 Lua 扩展 ──
if [[ -d "$install_dir/lua/wanxiang" ]]; then
  mkdir -p "$RIME_DIR/lua/wanxiang"
  cp "$install_dir/lua/wanxiang/"*.lua "$RIME_DIR/lua/wanxiang/"
  echo "  Lua: $(find "$RIME_DIR/lua/wanxiang" -name '*.lua' | wc -l) 个脚本"
fi
if [[ -d "$install_dir/lua/data" ]]; then
  mkdir -p "$RIME_DIR/lua/data"
  cp "$install_dir/lua/data/"* "$RIME_DIR/lua/data/"
  echo "  数据: $(find "$RIME_DIR/lua/data" -maxdepth 1 -type f | wc -l) 个文件"
fi

# ── 5. 部署构建 ──
info "正在构建 Rime 数据 ..."
# 构建失败 → 软处理: 不写版本标记(build 未生成, 下次运行重试), 保留 build/ 现状
if ! rime_deployer --build "$RIME_DIR" /usr/share/rime-data "$RIME_DIR/build" 2>&1; then
  warn "Rime 构建失败 (方案文件已复制, build 未生成); 可重跑: mise install"
  exit 0
fi

# ── 6. 注册 rime 到 fcitx5 profile (新机器首装时 profile 里只有 keyboard) ──
# fcitx5 退出时用内存态覆写 profile, 必须先停 fcitx5 再改文件, 否则改动会被冲掉
PROFILE="$HOME/.config/fcitx5/profile"
rime_missing() { [[ ! -f "$PROFILE" ]] || ! grep -q '^Name=rime$' "$PROFILE"; }

was_running=false
pgrep -x fcitx5 &>/dev/null && was_running=true
if $was_running && rime_missing; then
  fcitx5-remote -e &>/dev/null || true
  for _ in {1..25}; do pgrep -x fcitx5 &>/dev/null || break; sleep 0.2; done
fi

if rime_missing; then
  if pgrep -x fcitx5 &>/dev/null; then
    warn "  fcitx5 未及时退出, 跳过 profile 注册"
    warn "        请用 fcitx5-configtool 手动添加 Rime 输入法"
  else
    mkdir -p "$(dirname "$PROFILE")"
    if [[ -s "$PROFILE" ]] && grep -q '^\[Groups/0\]' "$PROFILE"; then
      # 追加到现有组的末尾 (编号取当前最大 Items 索引 +1)
      next=$(grep -oE '^\[Groups/0/Items/[0-9]+\]' "$PROFILE" | grep -oE '[0-9]+' | sort -n | tail -1)
      next=$(( ${next:-0} + 1 ))
      # 写穿符号链接: profile 是 dotfiles 管理的链接, 直接 mv 到它会替换链接本身;
      # readlink -f 解析出真实文件 (非链接时原样返回), 在其上原子替换 ——
      # 与 fcitx5 自己 safeSave 的 symlinkTarget 行为一致。
      tmp="$PROFILE.tmp.$$"
      target="$(readlink -f -- "$PROFILE")"
      awk -v idx="$next" '
        /^\[GroupOrder\]/ && !inserted {
          printf "[Groups/0/Items/%d]\n# Name\nName=rime\n# Layout\n# Layout=\n\n", idx
          inserted = 1
        }
        { print }
        END { if (!inserted) printf "[Groups/0/Items/%d]\n# Name\nName=rime\n# Layout\n# Layout=\n", idx }
      ' "$PROFILE" > "$tmp" && mv "$tmp" "$target"
      echo "  profile 已注册 rime 输入法"
    else
      # 无 profile 或结构异常: 直接写最小可用 profile (keyboard-us + rime)
      cat > "$PROFILE" <<'EOF'
[Groups/0]
# Group Name
Name=默认
# Layout
Default Layout=us
# Default Input Method
DefaultIM=keyboard-us

[Groups/0/Items/0]
# Name
Name=keyboard-us
# Layout
# Layout=

[Groups/0/Items/1]
# Name
Name=rime
# Layout
# Layout=

[GroupOrder]
0=默认
EOF
      echo "  profile 已创建并注册 rime 输入法"
    fi
  fi
fi

# ── 7. 重启 fcitx5 (此前在运行才拉起; 若已注册成功则新进程读新 profile) ──
if $was_running; then
  fcitx5 -r -d &>/dev/null &
  echo "已重启 fcitx5"
fi

# 版本标记放在全部步骤之后：profile 注册失败时下次 mise install 会重试，
# 而不是因为 marker 已匹配直接跳过。
echo "$version" > "$MARKER"

ok "万象拼音 $version 安装完成"
