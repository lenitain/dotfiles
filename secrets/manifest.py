#!/usr/bin/env python3
# secrets 清单解析器，供 tasks/secrets-encrypt、tasks/setup-secrets 共用：
# stdin 读 secrets/manifest.toml，stdout 输出 "<密文文件名>\t<$HOME 相对路径>"。

import sys
import tomllib

try:
    doc = tomllib.load(sys.stdin.buffer)
except (tomllib.TOMLDecodeError, UnicodeDecodeError) as e:
    sys.exit(f"清单不是合法 TOML: {e}")

secrets = doc.get("secrets")
if not isinstance(secrets, dict):
    sys.exit("清单缺少 [secrets] 表")

for name, target in secrets.items():
    if not isinstance(target, str):
        sys.exit(f"[secrets] {name!r} 的值必须是字符串")
    if not name or not target:
        sys.exit(f"[secrets] {name!r} 的名字和目标路径都不能为空")
    print(f"{name}\t{target}")
