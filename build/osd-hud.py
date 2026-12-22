#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
"""MangoOS volume and brightness HUD: macOS 26's, as Plasma's on-screen
display. plasmashell loads its OSD from the org.kde.plasma.workspace.osd
QML module; its Osd.qml is replaced with MangoOS's (desktop/osd/Osd.qml:
the Liquid Glass pill under the menu bar's right end) and the module is
told to read it from disk instead of the copy built into the plugin.
plasmashell's OSD service (osd.cpp) is untouched: it still sets osdValue,
icon and so on and shows the window. KWin's side is the mangoos_hud effect
(how it comes and goes) and the "HUD glass" patches in desktop/patches.py.
Fails the build if Plasma or Tahoe changed what this relies on, so it never
goes out half-applied."""
import pathlib, shutil, sys

OSD = pathlib.Path("/usr/lib64/qt6/qml/org/kde/plasma/workspace/osd")
OURS = pathlib.Path("/usr/share/mangoos/osd")
TAHOE_QML = pathlib.Path("/usr/lib64/qt6/qml/org/kde/mac/tahoe/launcher/mactahoelauncher.qmltypes")
SYMBOLS = pathlib.Path("/usr/share/plasma/plasmoids/org.kde.mac-tahoe-liquid-kde.controlcenter/contents/ui/symbols")

def fail(message):
    sys.exit(f"MangoOS HUD: {message}; update build/osd-hud.py")

# What MangoOS's Osd.qml uses: Tahoe's ControlGlass and its SF Symbols.
if "ControlGlass" not in TAHOE_QML.read_text():
    fail("Tahoe's org.kde.mac.tahoe.launcher has no ControlGlass")
for name in ("speaker-low", "speaker", "speaker-off", "sun-low", "sun"):
    if not (SYMBOLS / f"mttkde-control-{name}.svg").is_file():
        fail(f"Tahoe's mttkde-control-{name}.svg is missing")

qmldir = OSD / "qmldir"
text = qmldir.read_text()
if "\nOsd " not in text or " Osd.qml\n" not in text:
    fail("Plasma's OSD module no longer declares Osd.qml")
if not (OSD / "Osd.qml").is_file():
    fail("Plasma's OSD module has no Osd.qml on disk")
# "prefer" sends the engine to the plugin's built-in copy: read ours.
prefer = "prefer :/qt/qml/org/kde/plasma/workspace/osd/\n"
if prefer in text:
    qmldir.write_text(text.replace(prefer, ""))
elif "prefer " in text:
    fail("Plasma's OSD module prefers another path")

for name in ("Osd.qml", "vibrant.frag.qsb"):
    shutil.copy(OURS / name, OSD / name)
print("==> MangoOS HUD applied")
