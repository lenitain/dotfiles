# 供 tasks/setup-zrythm 使用：更新 Zrythm 的 QSettings INI 里的 MCP 设置。
#
# 只改 [General] 段的 mcpEnabled / mcpPort / mcpTokens，其余行原样保留。
# mcpTokens 是 QSettings 的 QStringList：逗号分隔，含逗号的项用双引号包起来。
# secret 从 stdin 原样读入，SHA-256 在这里算；argv 里不出现明文。

import hashlib
import os
import re
import stat
import sys
import tempfile

SECTION = "General"
TOKEN_KEY = "mcpTokens"


def split_list(value):
    """把 QSettings 的 QStringList 字符串拆成条目。"""
    entries = []
    buf = []
    quoted = False
    escaped = False
    for ch in value:
        if escaped:
            buf.append(ch)
            escaped = False
        elif quoted and ch == "\\":
            escaped = True
        elif ch == '"':
            quoted = not quoted
        elif ch == "," and not quoted:
            entries.append("".join(buf).strip())
            buf = []
        else:
            buf.append(ch)
    if escaped:
        buf.append("\\")
    if quoted:
        sys.exit(f"{TOKEN_KEY} 的引号不配对: {value!r}")
    entries.append("".join(buf).strip())
    return [entry for entry in entries if entry]


def quote(entry):
    if any(ch in entry for ch in ',"\\'):
        return '"' + entry.replace("\\", "\\\\").replace('"', '\\"') + '"'
    return entry


def render_list(entries):
    return ", ".join(quote(entry) for entry in entries)


def current_tokens(lines):
    section = None
    for line in lines:
        stripped = line.strip()
        if stripped.startswith("[") and stripped.endswith("]"):
            section = stripped[1:-1]
            continue
        if section != SECTION:
            continue
        match = re.match(r"\s*([^=\s]+)\s*=\s*(.*?)\s*$", line)
        if match and match.group(1) == TOKEN_KEY:
            return split_list(match.group(2))
    return []


def update_general(lines, values):
    """替换 [General] 里的指定键；缺失的键插在该段末尾。"""
    out = []
    section = None
    seen = set()
    found = False

    def flush_missing():
        for key, value in values.items():
            if key not in seen:
                out.append(f"{key}={value}\n")
                seen.add(key)

    for line in lines:
        stripped = line.strip()
        if stripped.startswith("[") and stripped.endswith("]"):
            if section == SECTION:
                flush_missing()
            section = stripped[1:-1]
            found = found or section == SECTION
            out.append(line if line.endswith("\n") else line + "\n")
            continue
        if section == SECTION:
            match = re.match(r"\s*([^=\s]+)\s*=\s*(.*?)\s*$", line)
            if match and match.group(1) in values:
                key = match.group(1)
                if key not in seen:
                    out.append(f"{key}={values[key]}\n")
                    seen.add(key)
                continue
        out.append(line if line.endswith("\n") else line + "\n")

    if section == SECTION:
        flush_missing()
    if not found:
        if out and out[-1].strip():
            out.append("\n")
        out.append(f"[{SECTION}]\n")
        for key, value in values.items():
            out.append(f"{key}={value}\n")
    return out


def main():
    if len(sys.argv) != 5:
        sys.exit(
            f"用法: {sys.argv[0]} <settings.ini> <token 名> <grant> <port>"
            "（secret 从 stdin 读）"
        )
    path, name, grant, port = sys.argv[1:]

    if not name or "|" in name or ":" in name:
        sys.exit("token 名不能为空，也不能包含 '|' 或 ':'")
    if grant not in {"query", "control", "full"}:
        sys.exit("grant 必须是 query、control 或 full")
    if not port.isdigit() or not 1 <= int(port) <= 65535:
        sys.exit("port 必须是 1-65535 的整数")
    port = str(int(port))

    if sys.stdin.isatty():
        sys.exit("secret 从 stdin 读；用法: printf '%s' \"$ZRYTHM_MCP_SECRET\" | ...")
    secret = sys.stdin.buffer.read()
    if not secret:
        sys.exit("stdin 没有 secret")
    digest = hashlib.sha256(secret).hexdigest()

    try:
        with open(path, encoding="utf-8") as f:
            lines = f.readlines()
    except FileNotFoundError:
        lines = []

    tokens = [
        entry for entry in current_tokens(lines) if entry.split("|", 1)[0] != name
    ]
    tokens.append(f"{name}|{grant}|{digest}")
    values = {
        "mcpEnabled": "true",
        "mcpPort": port,
        TOKEN_KEY: render_list(tokens),
    }

    updated = update_general(lines, values)
    if updated == lines:
        print("unchanged")
        return

    directory = os.path.dirname(path) or "."
    os.makedirs(directory, exist_ok=True)
    mode = stat.S_IMODE(os.stat(path).st_mode) if os.path.exists(path) else 0o644
    fd, temporary = tempfile.mkstemp(prefix=".Zrythm.conf.", dir=directory, text=True)
    try:
        with os.fdopen(fd, "w", encoding="utf-8", newline="\n") as f:
            f.writelines(updated)
        os.chmod(temporary, mode)
        os.replace(temporary, path)
    except BaseException:
        os.unlink(temporary)
        raise
    print("changed")


if __name__ == "__main__":
    main()
