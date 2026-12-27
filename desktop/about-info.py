#!/usr/bin/env python3
"""MangoOS About This Mac data: Tahoe's collector plus macOS-style fields.

Runs ``mac-tahoe-about-info`` and adds:
  family     model name for the title       ("Vivobook 15", like "MacBook Pro")
  subtitle   size and year line             ("15-inch, 2026")
  laptop     true for notebooks (laptop picture instead of a desktop)
  processor  macOS-style processor line     ("1.5 GHz 6-Core Intel Core 5 315")
  graphics   de-duplicated vendor words     ("Intel Graphics")
  disk_name  startup volume name            ("Bazzite")
  os_label   row label for the OS           ("MangoOS")
  os_version row value                      ("Bazzite 45.20261125")
"""
from __future__ import annotations

import json
import math
import os
import re
import subprocess
from pathlib import Path

DMI = Path("/sys/class/dmi/id")
LAPTOP_CHASSIS = {"8", "9", "10", "11", "14", "30", "31", "32"}
GENERIC = {"", "to be filled by o.e.m.", "default string", "system product name",
           "not applicable", "none", "o.e.m.", "unknown"}


def read(path: Path) -> str:
    try:
        return path.read_text(errors="ignore").strip()
    except OSError:
        return ""


def tahoe_info() -> dict:
    path = os.environ.get("PATH", "")
    env = dict(os.environ, PATH=f"{Path.home()}/.local/bin:{path}")
    try:
        out = subprocess.run(["mac-tahoe-about-info"], env=env, capture_output=True,
                             text=True, timeout=20).stdout
        return json.loads(out or "{}")
    except (OSError, subprocess.SubprocessError, ValueError):
        return {}


def family(info: dict) -> str:
    for name in ("product_family", "product_name"):
        value = read(DMI / name)
        if value.lower() not in GENERIC:
            # Drop trailing model codes: "Vivobook 15 F1504MA" -> family wins anyway.
            return value
    return info.get("vendor") or "Personal Computer"


def screen_inches() -> str:
    for edid in sorted(Path("/sys/class/drm").glob("card*-eDP-*/edid")) + \
                sorted(Path("/sys/class/drm").glob("card*-LVDS-*/edid")):
        try:
            data = edid.read_bytes()
        except OSError:
            continue
        if len(data) >= 23 and data[21] and data[22]:
            return f"{round(math.hypot(data[21], data[22]) / 2.54)}-inch"
    return ""


def processor(info: dict) -> str:
    chip = (info.get("chip") or "").strip()
    freq = ""
    for name in ("base_frequency", "cpuinfo_max_freq"):
        khz = read(Path("/sys/devices/system/cpu/cpu0/cpufreq") / name)
        if khz.isdigit():
            freq = f"{int(khz) / 1_000_000:.1f} GHz"
            break
    cores = re.match(r"\s*(\d+)", str(info.get("cores") or ""))
    parts = [freq, f"{cores.group(1)}-Core" if cores else "", chip]
    return " ".join(p for p in parts if p) or chip


def dedupe_words(text: str) -> str:
    words = (text or "").split()
    out = [w for i, w in enumerate(words) if i == 0 or w.lower() != words[i - 1].lower()]
    return " ".join(out)


def os_release() -> dict:
    values = {}
    for line in read(Path("/etc/os-release")).splitlines():
        key, _, value = line.partition("=")
        values[key] = value.strip().strip('"')
    return values


def disk_name(os_name: str) -> str:
    try:
        label = subprocess.run(["findmnt", "-no", "LABEL", "/sysroot"], capture_output=True,
                               text=True, timeout=5).stdout.strip()
        if not label:
            label = subprocess.run(["findmnt", "-no", "LABEL", "/"], capture_output=True,
                                   text=True, timeout=5).stdout.strip()
    except (OSError, subprocess.SubprocessError):
        label = ""
    if label and label.lower() not in {"root", "fedora"}:
        return label[:1].upper() + label[1:]
    return os_name


def main() -> None:
    info = tahoe_info()
    release = os_release()
    os_name = release.get("NAME") or info.get("os") or "Linux"
    version = re.sub(r"\s*\(.*\)", "", release.get("VERSION", "")).strip()
    image = "MangoOS" if Path("/usr/share/mangoos").is_dir() else os_name

    info["family"] = family(info)
    info["subtitle"] = ", ".join(p for p in (screen_inches(), str(info.get("year") or "")) if p)
    info["laptop"] = read(DMI / "chassis_type") in LAPTOP_CHASSIS
    info["processor"] = processor(info)
    info["graphics"] = dedupe_words(info.get("graphics", ""))
    # As on macOS (its "Macintosh HD"): the startup disk is "MangoOS HD" (as in Pantry and
    # Storage), and the OS row is the name with its own version.
    info["disk_name"] = "MangoOS HD" if image == "MangoOS" else disk_name(os_name)
    info["os_label"] = image
    own = read(Path("/usr/share/mangoos/version")).strip()
    if image == "MangoOS":
        info["os_version"] = own if own and own != "dev" else version
    else:
        info["os_version"] = f"{os_name} {version}".strip()
    print(json.dumps(info))


if __name__ == "__main__":
    main()
