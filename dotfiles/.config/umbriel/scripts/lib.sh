#!/bin/bash
# 通知 / 复制逻辑的共享实现。只 source，不直接执行。
#
# 截图 / OCR / 录屏 / 剪贴板 / 取色这几个脚本共用这一份。

# 通知统一入口：summary, body, 可选图标。
# 调用方可能开了 set -e，通知失败不该把成功操作变成失败。
notify() {
    local -a args=()
    if [ -n "${3:-}" ]; then
        args+=("-i" "$3")
    fi
    notify-send "${args[@]}" "$1" "$2" 9>&- || true
}

# wl-copy 会 fork 后台进程持有剪贴板并继承调用者的 stdio。
# 不重定向会让 "$(script)" / pipeline 永久等待；
# 9>&- 是别让那个后台进程攥住调用者的单例锁（锁就占在 fd 9 上）。
copy_stream() {
    if ! wl-copy >/dev/null 2>&1 9>&-; then
        notify "复制失败" "无法写入剪贴板"
        return 1
    fi
}

copy_path() {
    printf '%s' "$1" | copy_stream
}
