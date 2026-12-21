#!/usr/bin/env python3
"""Regenerate Tahoe's Tinted (Glass) icon themes with MangoOS's patched
generator (patches.py: one translucent glass plate for every app, as macOS
26 does), replacing the prebuilt ones Tahoe installed.

Usage: tinted-icons.py <tahoe checkout> <icon themes folder>
"""
import shutil
import subprocess
import sys
import tempfile
from pathlib import Path

src = Path(sys.argv[1]).resolve()
themes = Path(sys.argv[2]).resolve()
sys.path.insert(0, str(src / "src/scripts"))

import icon_toolset  # noqa: E402
from accent_colors import COLORS  # noqa: E402
from interface_icons import apply_interface_icons  # noqa: E402

with tempfile.TemporaryDirectory(prefix="mangoos-tinted-") as work:
    work = Path(work)
    staging = work / "themes"
    icon_toolset.unpack(src / "src/offline/icons" / (icon_toolset.BASE + ".tar.zst"), staging)
    apply_interface_icons(staging)
    generated = work / "generated"
    names = icon_toolset.installer_library(staging, generated, [("glass", COLORS["blue"], "Glass")],
                                           shared_tint=True, workers=max(1, min(32, len(__import__("os").sched_getaffinity(0)))))
    for name in names:
        target = themes / name
        if not (target / "index.theme").is_file():
            sys.exit(f"{target} was not installed by Tahoe")
        shutil.rmtree(target)
        shutil.move(generated / name, target)
        if shutil.which("gtk-update-icon-cache"):
            subprocess.run(["gtk-update-icon-cache", "-f", "-t", str(target)], check=False,
                           stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        print(f"==> Regenerated {name}")
