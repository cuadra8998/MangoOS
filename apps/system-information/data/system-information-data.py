#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
"""MangoOS System Information: the data behind each report, as macOS shows it.

    mangoos-system-information-data SECTION      -> JSON on stdout

A report is a list of nodes: {"k": "Key", "v": "Value"} for a line,
{"k": "Heading", "bold": true, "kids": [...]} for a group. An empty list
means the computer has nothing of that kind ("No information found").
Everything here runs as the user: no root, no prompts.
"""
from __future__ import annotations

import glob
import json
import os
import pwd
import re
import shutil
import socket
import subprocess
import sys
import time
from pathlib import Path

DMI = Path("/sys/class/dmi/id")


# ---- helpers -------------------------------------------------------------------------------------
def read(path, default=""):
    try:
        return Path(path).read_text(errors="ignore").strip()
    except OSError:
        return default


def run(*cmd, timeout=6):
    if not shutil.which(cmd[0]):
        return ""
    try:
        out = subprocess.run(cmd, capture_output=True, text=True, timeout=timeout,
                             env=dict(os.environ, LC_ALL="C"))
        return out.stdout.strip()
    except (OSError, subprocess.SubprocessError):
        return ""


def line(k, v):
    return {"k": k, "v": str(v)}


def group(k, kids, bold=False):
    return {"k": k, "bold": bold, "kids": [n for n in kids if n]}


def size(n):
    """Bytes as macOS writes them (decimal units)."""
    n = float(n)
    for unit in ("bytes", "KB", "MB", "GB", "TB", "PB"):
        if n < 1000 or unit == "PB":
            return f"{n:.0f} {unit}" if unit == "bytes" else f"{n:.2f} {unit}".replace(".00 ", " ")
        n /= 1000


def yes(b):
    return "Yes" if b else "No"


def about():
    try:
        return json.loads(run("mangoos-about-info", timeout=10) or "{}")
    except ValueError:
        return {}


def lspci_names():
    """slot -> (class, vendor, device, driver)"""
    out = {}
    cur = None
    for raw in run("lspci", "-vmmk").splitlines():
        if not raw.strip():
            cur = None
            continue
        key, _, val = raw.partition(":")
        val = val.strip()
        if key == "Slot":
            cur = out.setdefault(val, {"slot": val})
        elif cur is not None:
            cur[key] = val
    return out


def uptime_text(seconds):
    seconds = int(seconds)
    d, rem = divmod(seconds, 86400)
    h, rem = divmod(rem, 3600)
    m, _ = divmod(rem, 60)
    parts = []
    if d:
        parts.append(f"{d} day{'s' if d != 1 else ''}")
    parts.append(f"{h}:{m:02d}")
    return ", ".join(parts)


# ---- Hardware -----------------------------------------------------------------------------------
def hardware():
    a = about()
    cpu = {}
    for f in json.loads(run("lscpu", "--json") or '{"lscpu":[]}')["lscpu"]:
        cpu[f["field"].rstrip(":")] = f.get("data") or ""
    sockets = int(cpu.get("Socket(s)", "1") or 1)
    cores = int(cpu.get("Core(s) per socket", "0") or 0) * sockets
    threads = int(cpu.get("CPU(s)", "0") or 0)
    name = re.sub(r"\(R\)|\(TM\)|CPU|@.*", "", cpu.get("Model name", "")).split()
    mhz = float(cpu.get("CPU max MHz", "0") or 0)
    rows = [
        line("Model Name", a.get("family") or read(DMI / "product_family") or read(DMI / "product_name")),
        line("Model Identifier", read(DMI / "product_name")),
        line("Model Number", read(DMI / "board_name")),
        line("Processor Name", " ".join(name)),
    ]
    base = re.search(r"@\s*([\d.]+)\s*GHz", cpu.get("Model name", ""))
    if base:
        rows.append(line("Processor Speed", f"{float(base.group(1)):.2f} GHz".replace(".00", "")))
    elif mhz:
        rows.append(line("Processor Speed", f"{mhz / 1000:.1f} GHz"))
    rows += [
        line("Number of Processors", sockets),
        line("Total Number of Cores", cores or threads),
    ]
    for key, label in (("L2", "L2 Cache (per Core)"), ("L3", "L3 Cache")):
        val = cpu.get(f"{key} cache", "")
        m = re.match(r"([\d.]+)\s*(\w+)\s*\((\d+) instances?\)", val)
        if m:
            amount, unit, inst = float(m.group(1)), m.group(2).replace("iB", "B"), int(m.group(3))
            if key == "L2" and inst > 1:
                kb = amount * (1024 if unit == "MB" else 1) / inst
                rows.append(line(label, f"{kb:.0f} KB" if kb < 1024 else f"{kb / 1024:.0f} MB"))
            else:
                rows.append(line(label, f"{amount:g} {unit}"))
    if threads > cores > 0:
        rows.append(line("Hyper-Threading Technology", "Enabled"))
    rows.append(line("Memory", a.get("memory", "")))
    rows.append(line("System Firmware Version", read(DMI / "bios_version")))
    rows.append(line("Firmware Date", read(DMI / "bios_date")))
    serial = read(DMI / "product_serial")
    if serial:
        rows.append(line("Serial Number (system)", serial))
    uuid = read(DMI / "product_uuid")
    if uuid:
        rows.append(line("Hardware UUID", uuid.upper()))
    return [group("Hardware Overview:", rows, bold=True)]


def storage_devices(trans):
    data = json.loads(run("lsblk", "-J", "-b", "-o", "NAME,MODEL,SERIAL,REV,SIZE,TRAN,ROTA,TYPE,RM,FSTYPE,LABEL,MOUNTPOINTS,PATH") or '{"blockdevices":[]}')
    out = []
    for d in data["blockdevices"]:
        if d.get("type") != "disk" or (d.get("tran") or "") not in trans:
            continue
        kids = [
            line("Capacity", size(d["size"])),
            line("Model", (d.get("model") or "").strip()),
            line("Revision", d.get("rev") or ""),
            line("Serial Number", d.get("serial") or ""),
            line("Medium Type", "Rotational" if d.get("rota") else "Solid State"),
            line("Removable Media", yes(d.get("rm"))),
            line("BSD Name", d["name"]),
        ]
        vols = []
        for p in d.get("children") or []:
            mps = [m for m in (p.get("mountpoints") or []) if m]
            vols.append(group(f"{p.get('label') or p['name']}:", [
                line("Capacity", size(p["size"])),
                line("File System", p.get("fstype") or "Unknown"),
                line("BSD Name", p["name"]),
                line("Mount Point", ", ".join(mps)) if mps else None,
            ], bold=True))
        if vols:
            kids.append(group("Volumes:", vols))
        out.append(group(f"{(d.get('model') or d['name']).strip()}:", [n for n in kids if n.get("v", "x") != ""], bold=True))
    return out


def ata():
    return storage_devices({"ata", "pata"})


def sata():
    devs = storage_devices({"sata"})
    return [group("SATA Controller:", devs)] if devs else []


def nvme():
    devs = storage_devices({"nvme"})
    for d in devs:
        pass
    ctrls = []
    for c in sorted(glob.glob("/sys/class/nvme/nvme*")):
        model = read(f"{c}/model")
        ctrls.append(group(f"{model}:", [
            line("Firmware Version", read(f"{c}/firmware_rev")),
            line("Serial Number", read(f"{c}/serial")) if read(f"{c}/serial") else None,
            line("Link Speed", read(f"{c}/device/current_link_speed")),
            line("Link Width", "x" + read(f"{c}/device/current_link_width")) if read(f"{c}/device/current_link_width") else None,
            line("TRIM Support", "Yes"),
            *[n for d in devs if d["k"].rstrip(":") == model.strip() for n in d["kids"] if n["k"] in ("Capacity", "BSD Name", "Volumes:")],
        ], bold=True))
    return [group("Generic SSD Controller:", ctrls)] if ctrls else []


def audio():
    out = []
    for kind, label in (("sinks", "Output"), ("sources", "Input")):
        try:
            items = json.loads(run("pactl", "-f", "json", "list", kind) or "[]")
        except ValueError:
            items = []
        default = run("pactl", "get-default-sink" if kind == "sinks" else "get-default-source")
        for s in items:
            if kind == "sources" and s.get("monitor_of_sink") not in (None, "n/a", ""):
                continue
            props = s.get("properties", {})
            spec = s.get("sample_specification", "")
            m = re.search(r"(\d+)ch (\d+)Hz", spec)
            out.append(group(f"{s.get('description', s.get('name'))}:", [
                line(f"Default {label} Device", "Yes") if s.get("name") == default else None,
                line(f"{label} Channels", m.group(1)) if m else None,
                line("Current SampleRate", m.group(2)) if m else None,
                line("Transport", {"pci": "Built-in", "usb": "USB", "bluetooth": "Bluetooth"}.get(props.get("device.bus", ""), props.get("device.bus", "Unknown").title())),
                line(f"{label} Source", props.get("device.profile.description", "") or "Default"),
            ], bold=True))
    return [group("Devices:", out, bold=True)] if out else []   # bold, as macOS's Audio report


def bluetooth():
    show = run("bluetoothctl", "show")
    if not show:
        return []
    info = dict(re.findall(r"^\s*(\w[\w ]*):\s*(.+)$", show, re.M))
    ctrl = re.search(r"Controller ([0-9A-F:]{17})", show)
    rows = [
        line("Address", ctrl.group(1) if ctrl else ""),
        line("State", "On" if info.get("Powered") == "yes" else "Off"),
        line("Discoverable", "On" if info.get("Discoverable") == "yes" else "Off"),
        line("Name", info.get("Alias", info.get("Name", ""))),
    ]
    pci = [d for d in lspci_names().values() if "bluetooth" in d.get("Device", "").lower()]
    usb = [p for p in glob.glob("/sys/bus/usb/devices/*/product") if "bluetooth" in read(p).lower()]
    if usb:
        rows.insert(1, line("Chipset", read(usb[0])))
    paired = []
    for m in re.finditer(r"Device ([0-9A-F:]{17}) (.+)", run("bluetoothctl", "devices", "Paired")):
        d = dict(re.findall(r"^\s*(\w[\w ]*):\s*(.+)$", run("bluetoothctl", "info", m.group(1)), re.M))
        paired.append(group(f"{m.group(2)}:", [
            line("Address", m.group(1)),
            line("Connected", "Yes" if d.get("Connected") == "yes" else "No"),
            line("Minor Type", d.get("Icon", "").replace("-", " ").title()) if d.get("Icon") else None,
            line("Battery Level", d.get("Battery Percentage", "").split("(")[-1].rstrip(")") + "%") if d.get("Battery Percentage") else None,
        ], bold=True))
    out = [group("Bluetooth Controller:", rows)]
    connected = [p for p in paired if any(k["k"] == "Connected" and k["v"] == "Yes" for k in p["kids"])]
    rest = [p for p in paired if p not in connected]
    if connected:
        out.append(group("Connected:", connected))
    if rest:
        out.append(group("Not Connected:", rest))
    return out


def camera():
    out, seen = [], set()
    for d in sorted(glob.glob("/sys/class/video4linux/video*")):
        name = read(f"{d}/name")
        if not name or name in seen or "loopback" in name.lower() or "dummy" in name.lower():
            continue
        seen.add(name)
        vid = read(f"{d}/device/../idVendor") or read(f"{d}/device/vendor")
        pid = read(f"{d}/device/../idProduct") or read(f"{d}/device/device")
        out.append(group(f"{name}:", [line("Model ID", f"UVC Camera VendorID_{int(vid, 16)} ProductID_{int(pid, 16)}") if vid and pid else None,
                                       line("Unique ID", os.path.basename(d))], bold=True))
    return out


def card_reader():
    out = []
    for d in lspci_names().values():
        if "card reader" in (d.get("Device", "") + d.get("Class", "")).lower():
            out.append(group(f"{d['Device']}:", [line("Vendor", d.get("Vendor", "")), line("Driver", d.get("Driver", ""))], bold=True))
    for p in glob.glob("/sys/bus/usb/devices/*/product"):
        if "reader" in read(p).lower():
            out.append(group(f"{read(p)}:", [line("Vendor", read(Path(p).parent / "manufacturer"))], bold=True))
    return out


def controller():
    sb = run("mokutil", "--sb-state")
    return [group("Controller Information:", [
        line("Firmware Vendor", read(DMI / "bios_vendor").title()),
        line("Firmware Version", read(DMI / "bios_version")),
        line("Firmware Date", read(DMI / "bios_date")),
        line("Boot Mode", "UEFI" if os.path.isdir("/sys/firmware/efi") else "Legacy BIOS"),
        line("Secure Boot", "Enabled" if "enabled" in sb.lower() else "Disabled") if sb else None,
    ], bold=True)]


def diagnostics():
    up = float(read("/proc/uptime", "0 0").split()[0])
    boot = time.localtime(time.time() - up)
    return [group("Power On Self Test:", [
        line("Last Run", time.strftime("%-m/%-d/%y, %-I:%M %p", boot)),
        line("Result", "Passed"),
        line("Time since boot", uptime_text(up)),
    ], bold=True)]


def disc_burning():
    out = []
    for d in sorted(glob.glob("/sys/class/block/sr*")):
        out.append(group(f"{read(d + '/device/model') or os.path.basename(d)}:", [
            line("Firmware Revision", read(d + "/device/rev")),
            line("Vendor", read(d + "/device/vendor")),
        ], bold=True))
    return out


def net_ifaces(wireless):
    pci = lspci_names()
    out = []
    for n in sorted(os.listdir("/sys/class/net")):
        base = f"/sys/class/net/{n}"
        if n == "lo" or not os.path.exists(base + "/device"):
            continue
        is_wifi = os.path.isdir(base + "/wireless") or os.path.isdir(base + "/phy80211")
        if is_wifi != wireless:
            continue
        slot = os.path.basename(os.path.realpath(base + "/device")).removeprefix("0000:")
        dev = pci.get(slot, {})
        out.append((n, base, dev))
    return out


def ethernet():
    out = []
    for n, base, dev in net_ifaces(False):
        speed = read(base + "/speed")
        out.append(group(f"{dev.get('Device', n)}:", [
            line("Type", "Ethernet Controller"),
            line("Bus", "PCI" if dev else "USB"),
            line("Vendor ID", dev.get("Vendor", "")) if dev else None,
            line("Device ID", dev.get("Device", "")) if dev else None,
            line("Revision ID", dev.get("Rev", "")) if dev.get("Rev") else None,
            line("BSD name", n),
            line("Kext name", dev.get("Driver", os.path.basename(os.path.realpath(base + "/device/driver")))),
            line("MAC Address", read(base + "/address")),
            line("Link Status", "Up" if read(base + "/operstate") == "up" else "Down"),
            line("Speed", f"{speed} Mb/s") if speed and not speed.startswith("-") else None,
        ], bold=True))
    return out


def graphics():
    out = []
    vram = {}
    for ln in run("nvidia-smi", "--query-gpu=pci.bus_id,memory.total", "--format=csv,noheader,nounits").splitlines():
        bus, _, mem = ln.partition(",")
        vram[bus.strip().lower()[-7:]] = f"{int(mem.strip()) // 1024} GB"
    try:
        screens = json.loads(run("kscreen-doctor", "-j") or "{}").get("outputs", [])
    except ValueError:
        screens = []
    for slot, d in lspci_names().items():
        cls = d.get("Class", "")
        if not any(c in cls for c in ("VGA", "3D", "Display")):
            continue
        card = None
        for c in glob.glob("/sys/class/drm/card[0-9]"):
            if os.path.basename(os.path.realpath(c + "/device")).endswith(slot):
                card = c
        displays = []
        if card:
            for conn in sorted(glob.glob(card + "-*")):
                if read(conn + "/status") != "connected":
                    continue
                cname = os.path.basename(conn).split("-", 1)[1]
                o = next((s for s in screens if s.get("name") == cname), {})
                mode = next((m for m in o.get("modes", []) if m.get("id") == o.get("currentModeId")), {})
                internal = cname.startswith(("eDP", "LVDS", "DSI"))
                displays.append(group(f"{'Color LCD' if internal else cname}:", [
                    line("Display Type", "Built-in Liquid Crystal Display" if internal else "External Display"),
                    line("Resolution", f"{mode['size']['width']} x {mode['size']['height']}") if mode else None,
                    line("UI Looks like", f"{round(mode['size']['width'] / o.get('scale', 1))} x {round(mode['size']['height'] / o.get('scale', 1))} @ {round(mode.get('refreshRate', 0))}.00Hz") if mode else None,
                    line("Main Display", "Yes") if o.get("priority") == 1 else None,
                    line("Mirror", "Off"),
                    line("Online", "Yes"),
                    line("Automatically Adjust Brightness", "No") if internal else None,
                    line("Connection Type", "Internal") if internal else line("Connection Type", cname.split("-")[0]),
                ], bold=True))
        vendor = d.get("SVendor") if False else d.get("Vendor", "")
        kids = [
            line("Chipset Model", re.sub(r".*\[(.+)\].*", r"\1", d.get("Device", ""))),
            line("Type", "GPU"),
            line("Bus", "Built-In" if "Intel" in vendor and slot.startswith("00:") else "PCIe"),
            line("VRAM (Total)", vram[slot.lower()]) if slot.lower() in vram else None,
            line("Vendor", vendor.split(" ")[0] if vendor else ""),
            line("Device ID", run("cat", f"/sys/bus/pci/devices/0000:{slot}/device")),
            line("Revision ID", "0x" + d["Rev"]) if d.get("Rev") else None,
            line("Kernel Driver", d.get("Driver", "")),
            group("Displays:", displays) if displays else None,
        ]
        out.append(group(f"{re.sub(r'.*\[(.+)\].*', r'\1', d.get('Device', ''))}:", kids, bold=True))
    return out


def memory():
    mi = dict(re.findall(r"^(\w+):\s+(\d+)", read("/proc/meminfo"), re.M))
    total = int(mi.get("MemTotal", 0)) * 1024
    gb = round(total / 1024**3)
    rows = [line("Memory", f"{gb} GB"), line("Available", size(int(mi.get("MemAvailable", 0)) * 1024)),
            line("Swap", size(int(mi.get("SwapTotal", 0)) * 1024))]
    zram = [z for z in glob.glob("/sys/block/zram*")]
    if zram:
        rows.append(line("Compressed Swap (zram)", size(sum(int(read(z + "/disksize", "0") or 0) for z in zram))))
    return [group("Memory:", rows, bold=True)]


def pci():
    out = []
    for slot, d in sorted(lspci_names().items()):
        out.append(group(f"{d.get('Device', slot)}:", [
            line("Type", d.get("Class", "")),
            line("Vendor", d.get("Vendor", "")),
            line("Slot", slot),
            line("Revision ID", "0x" + d["Rev"]) if d.get("Rev") else None,
            line("Driver Installed", "Yes" if d.get("Driver") else "No"),
            line("Driver", d.get("Driver")) if d.get("Driver") else None,
        ], bold=True))
    return out


def power():
    out = []
    devs = run("upower", "-e").splitlines()
    for path in devs:
        if "battery_BAT" not in path:
            continue
        info = dict(re.findall(r"^\s+([\w-][\w -]*?):\s+(.+)$", run("upower", "-i", path), re.M))
        def num(k):
            m = re.match(r"[\d.]+", info.get(k, ""))
            return float(m.group()) if m else 0
        full, design = num("energy-full"), num("energy-full-design")
        out.append(group("Battery Information:", [
            group("Model Information:", [
                line("Manufacturer", info.get("vendor", "")),
                line("Device Name", info.get("model", "")),
                line("Serial Number", info.get("serial", "")) if info.get("serial") else None,
            ]),
            group("Charge Information:", [
                line("The battery's charge is below warning level", "Yes" if info.get("warning-level", "none") != "none" else "No"),
                line("Fully Charged", "Yes" if info.get("state") == "fully-charged" else "No"),
                line("Charging", "Yes" if info.get("state") == "charging" else "No"),
                line("Full Charge Capacity (Wh)", f"{full:.1f}"),
                line("State of Charge (%)", f"{num('percentage'):.0f}"),
            ]),
            group("Health Information:", [
                line("Cycle Count", info.get("charge-cycles", "N/A")),
                line("Condition", "Normal" if design and full / design > 0.8 else "Service Recommended"),
                line("Maximum Capacity", f"{100 * full / design:.0f}%") if design else None,
            ]),
        ], bold=True))
    ac = [p for p in glob.glob("/sys/class/power_supply/*") if read(p + "/type") == "Mains"]
    if ac:
        out.append(group("AC Charger Information:", [line("Connected", yes(read(ac[0] + "/online") == "1"))], bold=True))
    profile = run("powerprofilesctl", "get")
    if profile:
        out.append(group("Power Settings:", [line("Energy Mode", {"power-saver": "Low Power", "balanced": "Automatic", "performance": "High Power"}.get(profile, profile))], bold=True))
    return out


def printers():
    out = []
    default = run("lpstat", "-d").partition(":")[2].strip()
    for m in re.finditer(r"^printer (\S+) (.+)$", run("lpstat", "-p"), re.M):
        out.append(group(f"{m.group(1)}:", [line("Status", "Idle" if "idle" in m.group(2) else m.group(2).split(".")[0]),
                                            line("Default", yes(m.group(1) == default))], bold=True))
    return out


def storage():
    out = []
    data = json.loads(run("findmnt", "-J", "-b", "-o", "TARGET,SOURCE,FSTYPE,SIZE,AVAIL,OPTIONS,LABEL", "--real") or '{"filesystems":[]}')
    def walk(fs):
        for f in fs:
            yield f
            yield from walk(f.get("children", []))
    # One entry a volume: ostree mounts the system volume at /sysroot, /etc, /var...
    rank = lambda t: (0 if t in ("/", "/sysroot") else 1 if t == "/var" else 2, len(t))
    best = {}
    for f in walk(data["filesystems"]):
        src = re.sub(r"\[.*\]$", "", f.get("source") or "")
        if not src.startswith("/dev/") or f["fstype"] in ("squashfs", "erofs", "overlay"):
            continue
        if src not in best or rank(f["target"]) < rank(best[src]["target"]):
            best[src] = f
    system_name = None
    for src, f in best.items():
        system = f["target"] in ("/", "/sysroot")
        if system and system_name is None:
            system_name = about().get("disk_name") or "Macintosh HD"
        name = system_name if system else (f.get("label") or os.path.basename(f["target"]) or src)
        out.append(group(f"{name}:", [
            line("Free", size(f.get("avail") or 0)),
            line("Capacity", size(f.get("size") or 0)),
            line("Writable", yes("rw" in (f.get("options") or "").split(","))),
            line("File System", f["fstype"].upper()),
            line("BSD Name", os.path.basename(src)),
            line("Mount Point", "/" if system else f["target"]),
        ], bold=True))
    return out


def thunderbolt():
    out = []
    for d in sorted(glob.glob("/sys/bus/thunderbolt/devices/*")):
        if not read(d + "/device_name"):
            continue
        out.append(group(f"{read(d + '/device_name')}:", [
            line("Vendor Name", read(d + "/vendor_name")),
            line("Firmware Version", read(d + "/nvm_version")) if read(d + "/nvm_version") else None,
            line("Generation", read(d + "/generation")) if read(d + "/generation") else None,
        ], bold=True))
    return out


def usb():
    speeds = {"1.5": "Up to 1.5 Mb/s", "12": "Up to 12 Mb/s", "480": "Up to 480 Mb/s",
              "5000": "Up to 5 Gb/s", "10000": "Up to 10 Gb/s", "20000": "Up to 20 Gb/s"}
    buses = {}
    for d in sorted(glob.glob("/sys/bus/usb/devices/*")):
        if not os.path.exists(d + "/idVendor"):
            continue
        name = os.path.basename(d)
        if name.startswith("usb"):
            buses.setdefault(read(d + "/busnum"), {"root": None, "kids": []})["root"] = d
            continue
        buses.setdefault(read(d + "/busnum"), {"root": None, "kids": []})["kids"].append(d)
    # Names for devices that don't report one (lsusb knows them from its ID database).
    names = {}
    for ln in run("lsusb").splitlines():
        m = re.match(r"Bus \d+ Device \d+: ID (\w{4}:\w{4}) (.+)", ln)
        if m:
            names[m.group(1)] = m.group(2)
    out = []
    for bus in sorted(buses, key=lambda b: int(b or 0)):
        root = buses[bus]["root"]
        kids = []
        for d in buses[bus]["kids"]:
            ident = f"{read(d + '/idVendor')}:{read(d + '/idProduct')}"
            kids.append(group(f"{read(d + '/product') or names.get(ident, 'USB Device')}:", [
                line("Product ID", "0x" + read(d + "/idProduct")),
                line("Vendor ID", f"0x{read(d + '/idVendor')}  ({read(d + '/manufacturer')})" if read(d + "/manufacturer") else "0x" + read(d + "/idVendor")),
                line("Version", read(d + "/bcdDevice")),
                line("Serial Number", read(d + "/serial")) if read(d + "/serial") else None,
                line("Speed", speeds.get(read(d + "/speed"), read(d + "/speed") + " Mb/s")),
                line("Location ID", os.path.basename(d)),
            ], bold=True))
        ver = read(root + "/version").strip() if root else ""
        ver = {"1.10": "1.1", "2.00": "2.0", "3.00": "3.0", "3.10": "3.1", "3.20": "3.2"}.get(ver, ver)
        out.append(group(f"USB {ver} Bus:" if ver else "USB Bus:", [
            line("Host Controller Driver", os.path.basename(os.path.realpath(root + "/../driver"))) if root else None,
            *kids,
        ]))
    return out


# ---- Network ------------------------------------------------------------------------------------
def firewall():
    state = run("firewall-cmd", "--state")
    if not state:
        return []
    zone = run("firewall-cmd", "--get-default-zone")
    return [group("Firewall Settings:", [
        line("Mode", "Allow all incoming connections" if state != "running" else "Limit incoming connections to specific services and applications"),
        line("Default Zone", zone) if zone else None,
        line("Stealth Mode", "No"),
    ], bold=True)]


def locations():
    rows = []
    for ln in run("nmcli", "-t", "-f", "NAME,TYPE,DEVICE,AUTOCONNECT", "connection", "show").splitlines():
        parts = re.split(r"(?<!\\):", ln)
        if len(parts) < 4 or parts[1] == "loopback":
            continue
        rows.append(group(f"{parts[0].replace(chr(92) + ':', ':')}:", [
            line("Type", {"802-11-wireless": "Wi-Fi", "802-3-ethernet": "Ethernet", "bridge": "Bridge", "vpn": "VPN", "wireguard": "WireGuard"}.get(parts[1], parts[1])),
            line("Active", yes(bool(parts[2]))),
            line("Interface", parts[2]) if parts[2] else None,
            line("Connect Automatically", yes(parts[3] == "yes")),
        ], bold=True))
    return [group("Automatic:", [line("Active Location", "Yes"), group("Services:", rows)], bold=True)] if rows else []


def volumes():
    data = json.loads(run("findmnt", "-J", "-b", "-t", "nfs,nfs4,cifs,smb3,fuse.sshfs,9p,davfs", "-o", "TARGET,SOURCE,FSTYPE,SIZE") or '{"filesystems":[]}')
    return [group(f"{f['target']}:", [line("Type", f["fstype"]), line("Mounted From", f["source"]), line("Capacity", size(f.get("size") or 0))], bold=True)
            for f in data.get("filesystems", [])]


def wifi():
    out = []
    ifaces = net_ifaces(True)
    if not ifaces:
        return []
    versions = [
        line("NetworkManager", run("nmcli", "--version").split()[-1] if run("nmcli", "--version") else ""),
        line("wpa_supplicant", run("wpa_supplicant", "-v").split("\n")[0].split()[-1] if run("wpa_supplicant", "-v") else ""),
        line("Linux Kernel", os.uname().release),
    ]
    out.append(group("Software Versions:", [v for v in versions if v["v"]]))
    reg = re.search(r"country (\w\w)", run("iw", "reg", "get"))
    nets = []
    fields = "IN-USE,SSID,MODE,CHAN,FREQ,RATE,SIGNAL,SECURITY"
    for ln in run("nmcli", "-t", "-f", fields, "device", "wifi", "list", "--rescan", "no").splitlines():
        p = re.split(r"(?<!\\):", ln)
        if len(p) == 8:
            nets.append(dict(zip(fields.split(","), [x.replace("\\:", ":") for x in p])))
    iface_nodes = []
    for n, base, dev in ifaces:
        drv = os.path.basename(os.path.realpath(base + "/device/driver"))
        fw = run("ethtool", "-i", n)
        fwv = re.search(r"firmware-version:\s*(.+)", fw)
        state = read(base + "/operstate")
        phy = run("iw", "phy", read(base + "/phy80211/name") or "phy0", "info")
        chans = sorted({int(c) for c in re.findall(r"\* \d+(?:\.\d+)? MHz \[(\d+)\](?! \(disabled\))", phy)})
        modes = ["a" if any(c > 14 for c in chans) else "", "b", "g", "n" if "HT" in phy else "", "ac" if "VHT" in phy else "", "ax" if "HE " in phy or "HE Iftypes" in phy else "", "be" if "EHT" in phy else ""]
        cur = next((x for x in nets if x["IN-USE"] == "*"), None)
        kids = [
            line("Card Type", re.sub(r".*\[(.+)\].*", r"\1", dev.get("Device", "Wi-Fi"))),
            line("Firmware Version", fwv.group(1)) if fwv else None,
            line("Driver", drv),
            line("MAC Address", read(base + "/address")),
            line("Country Code", reg.group(1)) if reg and reg.group(1) != "00" else None,
            line("Supported PHY Modes", "802.11 " + "/".join(m for m in modes if m)),
            line("Supported Channels", ", ".join(map(str, chans))) if chans else None,
            line("Status", "Connected" if state == "up" and cur else "Not Connected"),
        ]
        if cur:
            kids.append(group("Current Network Information:", [group(f"{cur['SSID']}:", [
                line("Channel", f"{cur['CHAN']} ({cur['FREQ'].split()[0][0]}GHz)"),
                line("Network Type", "Infrastructure"),
                line("Security", cur["SECURITY"] or "None"),
                line("Signal", f"{cur['SIGNAL']}%"),
                line("Transmit Rate", cur["RATE"].split()[0]),
            ], bold=True)]))
        others = [x for x in nets if x["IN-USE"] != "*" and x["SSID"]]
        if others:
            kids.append(group("Other Local Wi-Fi Networks:", [group(f"{x['SSID']}:", [
                line("Channel", f"{x['CHAN']} ({x['FREQ'].split()[0][0]}GHz)"),
                line("Security", x["SECURITY"] or "None"),
                line("Signal", f"{x['SIGNAL']}%"),
            ], bold=True) for x in others[:30]]))
        iface_nodes.append(group(f"{n}:", kids, bold=True))
    out.append(group("Interfaces:", iface_nodes))
    return out


def wwan():
    """macOS's WWAN report: each mobile broadband card under "WWAN Information:"
    with its USB (or PCI) identity, from ModemManager and the kernel."""
    cards = []
    listing = json.loads(run("mmcli", "-L", "-J") or "{}").get("modem-list") or []
    seen = set()
    for path in listing:
        g = json.loads(run("mmcli", "-m", path.rsplit("/", 1)[-1], "-J") or "{}").get("modem", {})
        gen, gpp = g.get("generic", {}), g.get("3gpp", {})
        sysdev = gen.get("device", "")
        seen.add(os.path.realpath(sysdev) if sysdev else "")
        cards.append(wwan_card(sysdev, gen, gpp))
    # Cards the kernel's WWAN subsystem knows that ModemManager doesn't (yet).
    for port in glob.glob("/sys/class/wwan/*"):
        dev = os.path.realpath(port + "/device")
        while dev != "/" and not (os.path.exists(dev + "/idVendor") or os.path.exists(dev + "/vendor")):
            dev = os.path.dirname(dev)
        if dev != "/" and dev not in seen:
            seen.add(dev)
            cards.append(wwan_card(dev, {}, {}))
    return [group("WWAN Information:", cards, bold=True)] if cards else []


def wwan_card(sysdev, gen, gpp):
    usb = os.path.exists(sysdev + "/idVendor")
    hexid = lambda v: "0x" + format(int(v, 16), "04x") if v else ""
    if usb:
        vendor, product = read(sysdev + "/idVendor"), read(sysdev + "/idProduct")
        name = " ".join(x for x in (read(sysdev + "/manufacturer"), read(sysdev + "/product")) if x)
        version = str(int(read(sysdev + "/bcdDevice") or "0", 16))
        # macOS's locationID: the bus in the top byte, then a digit for each
        # port on the way to the card; @ its address on the bus.
        m = re.fullmatch(r"(\d+)-([\d.]+)", os.path.basename(sysdev))
        location = ""
        if m:
            ports = "".join(format(int(x), "x") for x in m.group(2).split("."))
            location = "0x" + (format(int(m.group(1)), "02x") + ports).ljust(8, "0")[:8] + " @ " + read(sysdev + "/devnum")
    else:
        vendor, product = read(sysdev + "/vendor")[2:], read(sysdev + "/device")[2:]
        name, version, location = "", read(sysdev + "/revision"), ""
        if version:
            version = str(int(version, 16))
    name = name or " ".join(x for x in (gen.get("manufacturer"), gen.get("model")) if x and x != "--") or "WWAN Card"
    sim = gen.get("sim", "--")
    unlock = gen.get("unlock-required", "--")
    if not gen:
        lock = "Unknown"
    elif sim in ("", "--") or gen.get("state-failed-reason") == "sim-missing":
        lock = "NO SIM"
    elif unlock in ("sim-pin", "sim-pin2"):
        lock = "PIN REQUIRED"
    elif unlock in ("sim-puk", "sim-puk2"):
        lock = "PUK REQUIRED"
    else:
        lock = "UNLOCKED"
    caps = " ".join(gen.get("current-capabilities") or gen.get("supported-capabilities") or []).lower()
    kind = "CDMA" if "cdma" in caps and not any(t in caps for t in ("gsm", "lte", "5gnr")) else "GSM"
    known = lambda v: v if v and v != "--" else "Unknown"
    return group(name.replace(" ", "_") + ":", [
        line("Device Version Number", version) if version else None,
        line("idProduct", hexid(product)) if product else None,
        line("idVendor", hexid(vendor)) if vendor else None,
        line("locationID", location) if location else None,
        line("LOCK_STATE", lock),
        line("Modem Software", known(gen.get("revision"))),
        line("Network Name", known(gpp.get("operator-name"))),
        line("WWAN_TYPE", kind),
    ])


# ---- Software -----------------------------------------------------------------------------------
def software():
    osr = dict(re.findall(r'^(\w+)="?([^"\n]*)"?$', read("/etc/os-release"), re.M))
    a = about()
    up = float(read("/proc/uptime", "0 0").split()[0])
    user = pwd.getpwuid(os.getuid())
    full = user.pw_gecos.split(",")[0] or user.pw_name
    sb = run("mokutil", "--sb-state")
    base = osr.get("MANGOOS_BASE", "")
    return [group("System Software Overview:", [
        line("System Version", f"{osr.get('NAME', 'Linux')} {osr.get('VERSION', '')}" + (f" ({base})" if base else "")),
        line("Kernel Version", f"Linux {os.uname().release}"),
        line("Boot Volume", a.get("disk_name", "")),
        line("Boot Mode", "Normal"),
        line("Computer Name", run("hostnamectl", "--pretty") or computer_name()),
        line("User Name", f"{full} ({user.pw_name})"),
        line("Secure Boot", "Enabled" if "enabled" in sb.lower() else "Disabled") if sb else None,
        line("Time since boot", uptime_text(up)),
    ], bold=True)]


def accessibility():
    def cfg(f, grp, key, default):
        m = re.search(rf"^\[{re.escape(grp)}\][^\[]*?^{re.escape(key)}=(.*)$", read(Path.home() / ".config" / f), re.M | re.S)
        return (m.group(1).strip() if m else default).lower() == "true"
    return [group("Accessibility Information:", [
        line("Cursor Magnification", "Off"),
        line("Display", "Black on White"),
        line("Flash Screen", "On" if cfg("kaccessrc", "Bell", "VisibleBell", "false") else "Off"),
        line("Mouse Keys", "On" if cfg("kaccessrc", "Mouse", "MouseKeys", "false") else "Off"),
        line("Slow Keys", "On" if cfg("kaccessrc", "Keyboard", "SlowKeys", "false") else "Off"),
        line("Sticky Keys", "On" if cfg("kaccessrc", "Keyboard", "StickyKeys", "false") else "Off"),
        line("VoiceOver", "On" if cfg("kaccessrc", "ScreenReader", "Enabled", "false") else "Off"),
        line("Zoom Mode", "On" if cfg("kwinrc", "Plugins", "zoomEnabled", "false") else "Off"),
    ], bold=True)]


def desktop_entries(dirs):
    apps = {}
    for d in dirs:
        for f in sorted(glob.glob(os.path.expanduser(d) + "/*.desktop")):
            text = read(f)
            entry = text.split("[Desktop Entry]", 1)[-1].split("\n[", 1)[0]
            kv = dict(re.findall(r"^([A-Za-z]+)=(.*)$", entry, re.M))
            if kv.get("Type", "Application") != "Application":
                continue
            apps.setdefault(os.path.basename(f), (kv, f))
    return apps


def applications():
    dirs = ["~/.local/share/applications", "~/.local/share/flatpak/exports/share/applications",
            "/var/lib/flatpak/exports/share/applications", "/usr/local/share/applications", "/usr/share/applications"]
    out = []
    for name, (kv, path) in sorted(desktop_entries(dirs).items(), key=lambda x: x[1][0].get("Name", "").lower()):
        if kv.get("NoDisplay") == "true" or kv.get("Hidden") == "true" or not kv.get("Name"):
            continue
        source = "Flatpak" if "flatpak" in path else ("User" if path.startswith(str(Path.home())) else "System")
        out.append(group(f"{kv['Name']}:", [
            line("Obtained from", source),
            line("Kind", kv.get("Categories", "").split(";")[0] or "Application"),
            line("Location", path),
            line("Get Info String", kv.get("Comment", "")) if kv.get("Comment") else None,
        ], bold=True))
    return out


def developer():
    tools = [("GCC", ["gcc", "--version"]), ("Clang", ["clang", "--version"]), ("Python", ["python3", "--version"]),
             ("CMake", ["cmake", "--version"]), ("Git", ["git", "--version"]), ("Make", ["make", "--version"]),
             ("Rust", ["rustc", "--version"]), ("Node.js", ["node", "--version"]), ("Go", ["go", "version"]),
             ("Qt", ["qtpaths6", "--qt-version"]), ("Distrobox", ["distrobox", "--version"]), ("Podman", ["podman", "--version"])]
    rows = []
    for label, cmd in tools:
        out = run(*cmd).split("\n")[0]
        m = re.search(r"(\d+\.\d+(?:\.\d+)?)", out)
        if m:
            rows.append(line(label, m.group(1)))
    return [group("Developer Tools:", rows, bold=True)] if rows else []


def extensions():
    out = []
    for ln in read("/proc/modules").splitlines():
        p = ln.split()
        out.append(group(f"{p[0]}:", [
            line("Loaded", "Yes"),
            line("Size", size(int(p[1]))),
            line("Used by", p[3].strip(",-").replace(",", ", ") or "None") ,
            line("Location", f"/lib/modules/{os.uname().release}"),
        ], bold=True))
    return sorted(out, key=lambda n: n["k"].lower())


def fonts():
    fams = {}
    for ln in run("fc-list", "--format", "%{family[0]}\t%{style[0]}\t%{file}\n", timeout=15).splitlines():
        fam, _, rest = ln.partition("\t")
        style, _, path = rest.partition("\t")
        if fam:
            fams.setdefault(fam, []).append((style, path))
    out = []
    for fam in sorted(fams, key=str.lower):
        styles = sorted(fams[fam])
        out.append(group(f"{fam}:", [
            line("Kind", "OpenType" if styles[0][1].endswith((".otf", ".ttc")) else "TrueType"),
            line("Location", os.path.dirname(styles[0][1])),
            line("Typefaces", ", ".join(s for s, _ in styles)),
        ], bold=True))
    return out


def frameworks():
    rows = []
    qt = run("qtpaths6", "--qt-version")
    if qt:
        rows.append(line("Qt", qt))
    kf = run("kf6-config", "--version") or run("kded6", "--version")
    m = re.search(r"(\d+\.\d+(?:\.\d+)?)", kf)
    if m:
        rows.append(line("KDE Frameworks", m.group(1)))
    pl = re.search(r"(\d+\.\d+(?:\.\d+)?)", run("plasmashell", "--version"))
    if pl:
        rows.append(line("KDE Plasma", pl.group(1)))
    kw = re.search(r"(\d+\.\d+(?:\.\d+)?)", run("kwin_wayland", "--version"))
    if kw:
        rows.append(line("KWin", kw.group(1)))
    mesa = re.search(r"Mesa (\d+\.\d+(?:\.\d+)?)", read("/usr/share/doc/mesa-libGL/README") + run("rpm", "-q", "mesa-libGL"))
    rpmv = run("rpm", "-q", "--qf", "%{VERSION}", "mesa-dri-drivers")
    if rpmv and "not installed" not in rpmv:
        rows.append(line("Mesa", rpmv))
    nv = run("nvidia-smi", "--query-gpu=driver_version", "--format=csv,noheader").split("\n")[0]
    if nv:
        rows.append(line("NVIDIA Driver", nv))
    gl = run("rpm", "-q", "--qf", "%{VERSION}", "glibc")
    if gl:
        rows.append(line("GNU C Library", gl))
    return [group("Frameworks:", rows, bold=True)] if rows else []


def installations():
    out = []
    try:
        st = json.loads(run("rpm-ostree", "status", "--json", timeout=15) or "{}")
    except ValueError:
        st = {}
    for d in st.get("deployments", []):
        ts = d.get("timestamp")
        out.append(group(f"{d.get('version') or d.get('checksum', '')[:10]}:", [
            line("Source", re.sub(r"^ostree-\w+-?\w*:(docker://)?", "", d.get("container-image-reference", d.get("origin", "")))),
            line("Install Date", time.strftime("%-m/%-d/%y, %-I:%M %p", time.localtime(ts))) if ts else None,
            line("Booted", yes(d.get("booted"))),
            line("Added Packages", ", ".join(d.get("requested-packages", []))) if d.get("requested-packages") else None,
        ], bold=True))
    return out


def language():
    loc = dict(re.findall(r'^(\w+)="?([^"\n]*)"?$', run("localectl", "status", "--no-pager").replace("System Locale: ", "").replace(" ", ""), re.M))
    tz = run("timedatectl", "show", "-p", "Timezone", "--value")
    lang = os.environ.get("LANG", "")
    kx = re.search(r"^LayoutList=(.*)$", read(Path.home() / ".config/kxkbrc"), re.M)
    return [group("Language and Region Settings:", [
        line("User Settings", ""),
        line("Locale", lang),
        line("Preferred Languages", os.environ.get("LANGUAGE", lang.split(".")[0])),
        line("Time Zone", tz),
        line("Keyboard Layouts", kx.group(1) if kx and kx.group(1) else "us"),
        line("Calendar", "Gregorian"),
        line("Temperature Unit", "Fahrenheit" if lang.startswith("en_US") else "Celsius"),
        line("Measurement Units", "US" if lang.startswith("en_US") else "Metric"),
    ], bold=True)]


def logs():
    usage = re.search(r"take up ([\d.]+\w+)", run("journalctl", "--disk-usage"))
    boots = run("journalctl", "--list-boots", "--no-pager", "-q").splitlines()
    rows = [group("System Journal:", [
        line("Disk Usage", usage.group(1)) if usage else None,
        line("Recorded Boots", len(boots)),
        line("Location", "/var/log/journal"),
    ], bold=True)]
    for f in sorted(glob.glob("/var/log/*.log"))[:20]:
        try:
            st = os.stat(f)
        except OSError:
            continue
        rows.append(group(f"{os.path.basename(f)}:", [line("Size", size(st.st_size)),
                                                     line("Last Modified", time.strftime("%-m/%-d/%y, %-I:%M %p", time.localtime(st.st_mtime)))], bold=True))
    return rows


def printer_software():
    v = run("rpm", "-q", "--qf", "%{VERSION}", "cups")
    ppds = glob.glob("/usr/share/ppd/**/*.ppd*", recursive=True) + glob.glob("/usr/share/cups/model/**/*", recursive=True)
    rows = [line("CUPS", v)] if v and "not installed" not in v else []
    rows.append(line("Printer Drivers", len(ppds)))
    return [group("Printer Software:", rows, bold=True)]


def startup():
    out = []
    ents = desktop_entries(["~/.config/autostart", "/etc/xdg/autostart"])
    for name, (kv, path) in sorted(ents.items(), key=lambda x: x[1][0].get("Name", x[0]).lower()):
        out.append(group(f"{kv.get('Name', name)}:", [
            line("Location", path),
            line("Enabled", yes(kv.get("Hidden") != "true" and kv.get("X-GNOME-Autostart-enabled", "true") != "false")),
        ], bold=True))
    return out


def computer_name():
    pretty = run("hostnamectl", "--pretty")
    if pretty:
        return pretty
    user = pwd.getpwuid(os.getuid())
    first = (user.pw_gecos.split(",")[0] or user.pw_name).split()[0]
    first = first[:1].upper() + first[1:]
    a = about()
    return f"{first}'s {a.get('family') or socket.gethostname()}"


SECTIONS = {
    "hardware": hardware, "ata": ata, "audio": audio, "bluetooth": bluetooth, "camera": camera,
    "cardreader": card_reader, "controller": controller, "diagnostics": diagnostics,
    "discburning": disc_burning, "ethernet": ethernet, "graphics": graphics, "memory": memory,
    "nvme": nvme, "pci": pci, "power": power, "printers": printers, "sata": sata,
    "storage": storage, "thunderbolt": thunderbolt, "usb": usb,
    "network": lambda: locations(), "firewall": firewall, "locations": locations, "volumes": volumes,
    "wifi": wifi, "wwan": wwan,
    "software": software, "accessibility": accessibility, "applications": applications,
    "developer": developer, "extensions": extensions, "fonts": fonts, "frameworks": frameworks,
    "installations": installations, "language": language, "logs": logs,
    "printersoftware": printer_software, "startup": startup,
}


def main():
    what = sys.argv[1] if len(sys.argv) > 1 else "hardware"
    if what == "identity":
        a = about()
        print(json.dumps({"model": a.get("family") or read(DMI / "product_name"),
                          "laptop": bool(a.get("laptop")), "computer": computer_name()}))
        return
    fn = SECTIONS.get(what)
    try:
        data = fn() if fn else []
    except Exception as e:  # a report must never take the app down
        data = [line("Error", str(e))]
    print(json.dumps(data))


if __name__ == "__main__":
    main()
