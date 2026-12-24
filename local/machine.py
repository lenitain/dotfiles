#!/usr/bin/env python3
# 探测本机硬件与运行中的 umbriel 状态，生成 local/machine.toml。
#
# 调用方：tasks/machine-detect。值来源：
#   显示器      umbriel outputs --json（运行中）；无 compositor 回退 DRM connector + EDID
#   mpv         GPU 厂商 + Vulkan ICD → gpu_api / hwdec
#   video_note  NVIDIA + CUDA → asr_device
#
# 已有 machine.toml 的输出注释与未连接的输出会保留；内容没变不重写，输出 unchanged。

import ctypes.util
import json
import os
import re
import shutil
import stat
import struct
import subprocess
import sys
import tempfile
import tomllib
from pathlib import Path

SYS_DRM = Path("/sys/class/drm")
VULKAN_ICD_DIRS = (
    Path("/usr/share/vulkan/icd.d"),
    Path("/usr/local/share/vulkan/icd.d"),
    Path("/etc/vulkan/icd.d"),
)
VENDOR_NAMES = {"0x1002": "amd", "0x10de": "nvidia", "0x8086": "intel"}
INTERNAL_PREFIXES = ("edp-", "lvds-", "dsi-")

HEADER = """\
# 本机描述：随机器而变的值，dotfiles 的模板从这里读。
#
# 由 `mise run machine-detect` 从本机硬件与运行中的 umbriel 状态生成，不入库
# （根 .gitignore 忽略 local/machine.toml）。内容没变就不重写；重跑刷新硬件探测值，
# 显示器布局以当前 umbriel 状态为准（无 compositor 时保留已有输出）。读它的模板：
#
#   templates/umbriel/outputs.toml.tera        显示器布局 + 合盖钩子
#   templates/mpv/mpv.conf.tera                视频后端与硬解
#   templates/video-note/config.toml.tera      ASR 设备
"""


def is_internal(name):
    return name.lower().startswith(INTERNAL_PREFIXES)


def gpu_vendors():
    """按 PCI class 列出显示控制器厂商，去重保序。"""
    if not SYS_DRM.exists():
        return []
    vendors = []
    for card in sorted(SYS_DRM.iterdir()):
        if not re.fullmatch(r"card\d+", card.name):
            continue
        try:
            cls = (card / "device" / "class").read_text().strip()
            vendor = (card / "device" / "vendor").read_text().strip()
        except OSError:
            continue
        if not cls.startswith("0x03"):
            continue
        name = VENDOR_NAMES.get(vendor, vendor)
        if name not in vendors:
            vendors.append(name)
    return vendors


def has_nvidia_driver():
    return Path("/proc/driver/nvidia/version").exists()


def mpv_gpu_api(vendors):
    keywords = {
        "amd": ("radeon", "amdvlk", "amd"),
        "intel": ("intel",),
        "nvidia": ("nvidia",),
    }
    wanted = [word for vendor in vendors for word in keywords.get(vendor, ())]
    if not wanted:
        return "opengl"
    for directory in VULKAN_ICD_DIRS:
        if not directory.is_dir():
            continue
        for path in sorted(directory.glob("*.json")):
            try:
                data = json.loads(path.read_text())
            except (OSError, ValueError):
                continue
            library = str(data.get("ICD", {}).get("library_path", ""))
            text = f"{path.name} {library}".lower()
            if any(sw in text for sw in ("lvp", "lavapipe", "swiftshader")):
                continue
            if any(word in text for word in wanted):
                return "vulkan"
    return "opengl"


def mpv_hwdec(vendors):
    if "nvidia" in vendors and has_nvidia_driver():
        return "nvdec"
    if any(vendor in ("amd", "intel") for vendor in vendors):
        return "vaapi"
    return "no"


def asr_device(vendors):
    if "nvidia" not in vendors or not has_nvidia_driver():
        return "cpu"
    return "cuda" if ctypes.util.find_library("cuda") else "cpu"


def format_refresh(refresh_mhz):
    whole, frac = divmod(int(refresh_mhz), 1000)
    if frac == 0:
        return str(whole)
    return f"{whole}.{frac:03d}".rstrip("0")


def format_scale(scale):
    text = f"{float(scale):.3f}".rstrip("0").rstrip(".")
    if "." not in text:
        text += ".0"
    return text


def format_mode(mode):
    base = f"{int(mode['width'])}x{int(mode['height'])}"
    mhz = mode.get("refresh_mhz")
    if mhz is None:
        return base
    return f"{base}@{format_refresh(mhz)}"


def probe_live_outputs():
    """读取运行中 umbriel 的输出状态；不可用或解析失败返回 None。"""
    if not shutil.which("umbriel"):
        return None
    try:
        result = subprocess.run(
            ["umbriel", "outputs", "--json"],
            capture_output=True,
            text=True,
            timeout=5,
            check=False,
        )
    except (OSError, subprocess.TimeoutExpired):
        return None
    if result.returncode != 0:
        return None
    try:
        raw = json.loads(result.stdout)
    except ValueError:
        return None
    if not isinstance(raw, list):
        return None
    outputs = []
    for item in raw:
        if not isinstance(item, dict):
            continue
        name = item.get("name")
        modes = item.get("modes")
        if not isinstance(name, str) or not isinstance(modes, list) or not modes:
            continue
        current = next((m for m in modes if m.get("current")), None)
        preferred = next((m for m in modes if m.get("preferred")), None)
        mode = current or preferred or modes[0]
        position = item.get("position") or {}
        outputs.append(
            {
                "name": name,
                "internal": is_internal(name),
                "mode": format_mode(mode),
                "scale": float(item.get("scale", 1.0)),
                "position": [
                    int(position.get("x", 0)),
                    int(position.get("y", 0)),
                ],
            }
        )
    return outputs or None


def edid_preferred_mode(path):
    """从 EDID 第一个详细时序描述符算首选模式与刷新率（mHz 取整）。"""
    try:
        data = path.read_bytes()
    except OSError:
        return None
    if len(data) < 128:
        return None
    for index in range(4):
        block = data[54 + index * 18 : 54 + (index + 1) * 18]
        if len(block) < 18:
            break
        clock = struct.unpack_from("<H", block, 0)[0] * 10_000  # Hz
        if clock == 0:
            continue  # monitor descriptor，不是时序
        h_active = block[2] | ((block[4] & 0xF0) << 4)
        h_blank = block[3] | ((block[4] & 0x0F) << 8)
        v_active = block[5] | ((block[7] & 0xF0) << 4)
        v_blank = block[6] | ((block[7] & 0x0F) << 8)
        total = (h_active + h_blank) * (v_active + v_blank)
        if not h_active or not v_active or not total:
            continue
        refresh_mhz = round(clock * 1000 / total)
        return f"{h_active}x{v_active}@{format_refresh(refresh_mhz)}"
    return None


def probe_drm_outputs():
    """无 compositor 时按 DRM connector 探测已连接显示器。"""
    if not SYS_DRM.exists():
        return []
    outputs = []
    seen = set()
    for connector in sorted(SYS_DRM.glob("card[0-9]*-*")):
        match = re.fullmatch(r"card\d+-(.+)", connector.name)
        if not match:
            continue
        name = match.group(1)
        if name in seen:
            continue
        try:
            status = (connector / "status").read_text().strip()
        except OSError:
            continue
        if status != "connected":
            continue
        mode = edid_preferred_mode(connector / "edid")
        if mode is None:
            try:
                first = (connector / "modes").read_text().splitlines()[0].strip()
            except (OSError, IndexError):
                first = ""
            parsed = re.match(r"(\d+)x(\d+)", first)
            if not parsed:
                continue
            mode = f"{parsed.group(1)}x{parsed.group(2)}@60"
        seen.add(name)
        outputs.append(
            {
                "name": name,
                "internal": is_internal(name),
                "mode": mode,
                "scale": 1.0,
                "position": [0, 0],
            }
        )
    # 内屏排首位，作为原点主屏；其余按连接器名排序，布局顺序稳定。
    outputs.sort(key=lambda entry: (not entry["internal"], entry["name"]))
    return outputs


def load_existing(path):
    try:
        with open(path, "rb") as f:
            doc = tomllib.load(f)
    except FileNotFoundError:
        return []
    except (OSError, tomllib.TOMLDecodeError) as e:
        sys.exit(f"读取已有 {path} 失败: {e}")
    raw = doc.get("output")
    if raw is None:
        return []
    if not isinstance(raw, list):
        sys.exit(f"{path}: output 应为 [[output]] 数组")
    entries = []
    for item in raw:
        if not isinstance(item, dict) or not isinstance(item.get("name"), str):
            sys.exit(f"{path}: output 条目缺少 name")
        name = item["name"]
        mode = item.get("mode")
        if not isinstance(mode, str) or not mode:
            sys.exit(f"{path}: output {name} 缺少 mode")
        position = item.get("position", [0, 0])
        if not isinstance(position, list) or len(position) != 2:
            sys.exit(f"{path}: output {name} 的 position 应为 [x, y]")
        try:
            position = [int(position[0]), int(position[1])]
            scale = float(item.get("scale", 1.0))
        except (TypeError, ValueError):
            sys.exit(f"{path}: output {name} 的 position/scale 不是数字")
        comment = item.get("comment")
        if comment is not None and not isinstance(comment, str):
            sys.exit(f"{path}: output {name} 的 comment 应为字符串")
        entries.append(
            {
                "name": name,
                "internal": bool(item.get("internal")) or is_internal(name),
                "mode": mode,
                "scale": scale,
                "position": position,
                "comment": " ".join(comment.splitlines()) if comment else None,
            }
        )
    return entries


def logical_width(entry):
    try:
        width = int(entry["mode"].split("x", 1)[0])
    except (KeyError, ValueError):
        return 0.0
    return width / entry["scale"] if entry["scale"] else float(width)


def merge_live(live, existing):
    """实时状态为准；保留已有 comment，实时列表里没有的旧输出也保留。"""
    comments = {entry["name"]: entry.get("comment") for entry in existing}
    merged = []
    seen = set()
    for entry in live:
        if entry["name"] in seen:
            continue
        seen.add(entry["name"])
        comment = comments.get(entry["name"])
        if comment:
            entry["comment"] = comment
        merged.append(entry)
    for entry in existing:
        if entry["name"] not in seen:
            merged.append(entry)
    return merged


def merge_fallback(drm, existing):
    """无 compositor：已有输出原样保留，新连接的按 EDID 追加到右侧。"""
    entries = [dict(entry) for entry in existing]
    known = {entry["name"] for entry in entries}
    right = max(
        (entry["position"][0] + logical_width(entry) for entry in entries),
        default=0.0,
    )
    for entry in drm:
        if entry["name"] in known:
            continue
        added = dict(entry)
        added["position"] = [round(right), 0]
        right += logical_width(added)
        entries.append(added)
    return entries


def toml_str(value):
    return json.dumps(value, ensure_ascii=False)


def render(mpv_api, hwdec, asr, outputs):
    lines = [HEADER.rstrip("\n"), ""]
    if not outputs:
        # 顶层声明；写在 [video_note] 之后会被 TOML 归进该表。
        lines.extend(["output = []", ""])
    lines.extend(
        [
            "[mpv]",
            "# 视频后端：vulkan / opengl / auto；硬解：auto-safe / no / vaapi / nvdec",
            f"gpu_api = {toml_str(mpv_api)}",
            f"hwdec = {toml_str(hwdec)}",
            "",
            "[video_note]",
            "# ASR 设备：cpu / cuda（装了 CUDA 的 N 卡才填 cuda）",
            f"asr_device = {toml_str(asr)}",
            "",
            '# 显示器：顺序就是布局顺序。每项是一个 [output."<name>"] 表的内容。',
            "# internal = true 的那台是内屏：合盖时从桌面摘掉，开盖时放回。",
            "# 台式机没有内屏，就不给任何一项写 internal。",
        ]
    )
    for out in outputs:
        lines.extend(
            [
                "[[output]]",
                f"name = {toml_str(out['name'])}",
            ]
        )
        if out["internal"]:
            lines.append("internal = true")
        lines.extend(
            [
                f"mode = {toml_str(out['mode'])}",
                f"scale = {format_scale(out['scale'])}",
                f"position = [{out['position'][0]}, {out['position'][1]}]",
            ]
        )
        if out.get("comment"):
            lines.append(f"comment = {toml_str(out['comment'])}")
        lines.append("")
    return "\n".join(lines).rstrip("\n") + "\n"


def write(path, content):
    try:
        current = path.read_text(encoding="utf-8")
    except FileNotFoundError:
        current = None
    except OSError as e:
        sys.exit(f"读取 {path} 失败: {e}")
    if current == content:
        print("unchanged")
        return
    path.parent.mkdir(parents=True, exist_ok=True)
    mode = stat.S_IMODE(path.stat().st_mode) if path.exists() else 0o644
    fd, temporary = tempfile.mkstemp(
        prefix=f".{path.name}.", dir=path.parent, text=True
    )
    try:
        with os.fdopen(fd, "w", encoding="utf-8", newline="\n") as f:
            f.write(content)
        os.chmod(temporary, mode)
        os.replace(temporary, path)
    except BaseException:
        try:
            os.unlink(temporary)
        except OSError:
            pass
        raise
    print("changed")


def main():
    if len(sys.argv) > 2:
        sys.exit(f"用法: {sys.argv[0]} [machine.toml 路径]")
    path = (
        Path(sys.argv[1])
        if len(sys.argv) == 2
        else Path(__file__).with_name("machine.toml")
    )

    existing = load_existing(path)
    vendors = gpu_vendors()

    live = probe_live_outputs()
    if live is not None:
        outputs = merge_live(live, existing)
    else:
        if existing:
            print(
                "未发现运行中的 umbriel，沿用已有显示器配置",
                file=sys.stderr,
            )
        else:
            print(
                "未发现运行中的 umbriel，显示器按 DRM/EDID 推断",
                file=sys.stderr,
            )
        outputs = merge_fallback(probe_drm_outputs(), existing)

    content = render(
        mpv_gpu_api(vendors),
        mpv_hwdec(vendors),
        asr_device(vendors),
        outputs,
    )
    write(path, content)


if __name__ == "__main__":
    main()
