#!/usr/bin/env python3
"""
gen-keys.py — 给 node.yml 换一套全新的 REALITY 身份。

用法:
    mise run xray-gen-keys              # 只在密钥字段为空时生成
    mise run xray-gen-keys -- --force   # 覆盖已有密钥（已有客户端会全部断连）

说明:
    - 密钥字段为空时才会写，避免误覆盖线上节点的身份；
    - 服务端参数（端口 / dest / SNI / flow）原样保留；
    - 写完还要走三步才生效：
        mise run secrets-encrypt
        mise run xray-deploy
        mise run xray-gen-singbox
"""
import base64
import secrets
import sys
import uuid
from pathlib import Path

try:
    import yaml
    from cryptography.hazmat.primitives import serialization
    from cryptography.hazmat.primitives.asymmetric.x25519 import X25519PrivateKey
except ImportError as e:
    sys.exit(
        f"缺少依赖 {e.name}。安装: sudo pacman -S python-yaml python-cryptography"
    )

KEY_FIELDS = ("xray_uuid", "xray_private_key", "xray_public_key", "xray_short_id")


def write_field(text: str, name: str, value: str) -> str:
    """替换 node.yml 里 `name: "..."` 这一行的值，保留其余内容和注释。"""
    needle = f"{name}: "
    lines = text.splitlines(keepends=True)
    for i, line in enumerate(lines):
        if line.startswith(needle):
            lines[i] = f'{name}: "{value}"\n'
            return "".join(lines)
    sys.exit(f"ERROR: node.yml 里没有 {name} 字段")


def main() -> None:
    args = sys.argv[1:]
    force = "--force" in args
    if any(a != "--force" for a in args):
        print(__doc__)
        sys.exit(1)

    repo_root = Path(__file__).resolve().parent.parent
    target = repo_root / "node.yml"
    template = repo_root / "node.template.yml"

    if not target.exists():
        if not template.exists():
            sys.exit(f"ERROR: 既没有 {target} 也没有 {template}")
        target.write_text(template.read_text())
        target.chmod(0o600)
        print(f"已从模板创建 {target}")

    text = target.read_text()
    current = yaml.safe_load(text) or {}
    if all(current.get(f) for f in KEY_FIELDS) and not force:
        sys.exit(
            f"ERROR: {target} 里已有密钥，拒绝覆盖。\n"
            "       这会把节点换成新身份，已有客户端全部断连。\n"
            "       确认要换就加 --force（mise run xray-gen-keys -- --force）。"
        )

    priv = X25519PrivateKey.generate()
    priv_bytes = priv.private_bytes(
        serialization.Encoding.Raw, serialization.PrivateFormat.Raw, serialization.NoEncryption()
    )
    pub_bytes = priv.public_key().public_bytes(
        serialization.Encoding.Raw, serialization.PublicFormat.Raw
    )

    values = {
        "xray_uuid": str(uuid.uuid4()),
        "xray_private_key": base64.b64encode(priv_bytes).decode(),
        "xray_public_key": base64.b64encode(pub_bytes).decode(),
        "xray_short_id": secrets.token_hex(4),
    }
    for name, value in values.items():
        text = write_field(text, name, value)
    target.write_text(text)
    target.chmod(0o600)

    pub_urlsafe = base64.urlsafe_b64encode(pub_bytes).rstrip(b"=").decode()
    print(f"✅ {target} 已写入一套新密钥\n")
    print("连接参数:")
    print(f"  uuid       : {values['xray_uuid']}")
    print(f"  public_key : {pub_urlsafe}")
    print(f"  short_id   : {values['xray_short_id']}")
    print("\n下一步:")
    print("  mise run secrets-encrypt")
    print("  mise run xray-deploy")
    print("  mise run xray-gen-singbox")


if __name__ == "__main__":
    main()
