#!/usr/bin/python3 -I
"""Version and copyright lines for an app's About window (macOS's About panel).

Usage: mangoos-app-about-info APP_ID DESKTOP_FILE EXECUTABLE   (any may be "")
Prints JSON: {"version": "26.12.0", "copyright": "© KDE", "license": "GPL-2.0+"}

Where the values come from, first hit wins:
  version    Flatpak's installed version, the RPM that owns the executable,
             then the newest release in the app's AppStream file
  copyright  the AppStream file's developer ("© KDE")
  license    the AppStream file's project licence, then Flatpak's or the RPM's
             (an RPM's long list of licences is left out)
"""
from __future__ import annotations

import json
import os
import re
import subprocess
import sys
import xml.etree.ElementTree as ET
from pathlib import Path

HOME = Path.home()
FLATPAK_ROOTS = [HOME / ".local/share/flatpak/app", Path("/var/lib/flatpak/app")]


def run(*cmd: str) -> str:
    try:
        return subprocess.run(cmd, capture_output=True, text=True, timeout=4).stdout
    except (OSError, subprocess.TimeoutExpired):
        return ""


def flatpak_id(app_id: str, desktop: str) -> str:
    for candidate in (Path(desktop).stem if desktop else "", app_id):
        if candidate and any((root / candidate).is_dir() for root in FLATPAK_ROOTS):
            return candidate
    return ""


def metainfo_files(app_id: str, desktop: str, flatpak: str) -> list[Path]:
    names = {n for n in (app_id, Path(desktop).stem if desktop else "", flatpak) if n}
    dirs = [Path("/usr/share/metainfo"), Path("/usr/share/appdata")]
    if flatpak:
        dirs = [root / flatpak / "current/active/files/share/metainfo" for root in FLATPAK_ROOTS] + dirs
    found = []
    for d in dirs:
        for name in names:
            for suffix in (".metainfo.xml", ".appdata.xml"):
                if (d / (name + suffix)).is_file():
                    found.append(d / (name + suffix))
    if found or not desktop:
        return found
    # Otherwise the file whose launchable is this desktop file.
    wanted = Path(desktop).name
    for d in dirs[-2:]:
        for f in d.glob("*.xml") if d.is_dir() else []:
            try:
                if f">{wanted}<" in f.read_text(errors="ignore"):
                    found.append(f)
            except OSError:
                pass
    return found


def from_metainfo(files: list[Path]) -> dict:
    for f in files:
        try:
            root = ET.parse(f).getroot()
        except (ET.ParseError, OSError):
            continue
        developer = root.findtext("developer/name") or root.findtext("developer_name") or ""
        release = root.find("releases/release")
        return {"developer": developer.strip(),
                "license": (root.findtext("project_license") or "").strip(),
                "version": release.get("version", "") if release is not None else ""}
    return {}


def main(argv: list[str]) -> None:
    app_id, desktop, exe = (argv + ["", "", ""])[:3]
    flatpak = flatpak_id(app_id, desktop)
    meta = from_metainfo(metainfo_files(app_id, desktop, flatpak))
    version = licence = ""
    if flatpak:
        info = run("flatpak", "info", flatpak)
        version = (re.search(r"^\s*Version:\s*(.+)$", info, re.M) or [None, ""])[1]
        licence = (re.search(r"^\s*License:\s*(.+)$", info, re.M) or [None, ""])[1]
    elif exe and os.path.isabs(exe):
        out = run("rpm", "-qf", exe, "--qf", "%{VERSION}\t%{LICENSE}").strip()
        if "\t" in out and "not owned" not in out:
            version, licence = out.split("\t", 1)
    if not (version.strip() or meta) and (app_id + Path(desktop).stem).startswith("org.mangoos"):
        # MangoOS's own apps ship with the image: its version is theirs.
        os_release = Path("/usr/lib/os-release").read_text(errors="ignore")
        version = (re.search(r'^VERSION_ID="?([^"\n]*)', os_release, re.M) or [None, ""])[1]
        meta = {"developer": "MangoOS", "license": "GPL-2.0-or-later"}
    version = version.strip() or meta.get("version", "")
    licence = meta.get("license") or licence.strip()
    if len(licence) > 40:
        licence = ""
    print(json.dumps({"version": version,
                      "copyright": "© " + meta["developer"] if meta.get("developer") else "",
                      "license": licence}))


if __name__ == "__main__":
    main(sys.argv[1:])
