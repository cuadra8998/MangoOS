#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
"""MangoOS lock screen: macOS 26's, in KDE's lock screen package. Its
LockScreenUi.qml is replaced with MangoOS's (the date and the Liquid Glass
clock at the top, the picture, name and password pill low in the middle,
FingerID); KDE's password handling (kscreenlocker's authenticator) is
untouched, and the lock screen's settings (config.xml) gain MangoOS's.
Fails the build if KDE changed the lines we patch, so it never goes out
half-applied."""
import pathlib, shutil, sys

LOCK = pathlib.Path("/usr/share/plasma/shells/org.kde.plasma.desktop/contents/lockscreen")
OURS = pathlib.Path("/usr/share/mangoos/lockscreen")

def patch(path, edits):
    text = path.read_text()
    for label, old, new in edits:
        if new in text:
            continue
        if old not in text:
            sys.exit(f"MangoOS lock screen: '{label}' no longer matches {path.name}; update build/lockscreen-patch.py")
        text = text.replace(old, new, 1)
    path.write_text(text)

# The lock screen itself is MangoOS's (desktop/lockscreen/LockScreenUi.qml),
# in place of Plasma's: macOS 26's layout, built on the same authenticator
# (kscreenlocker does the unlocking). Plasma's MainBlock.qml goes unused.
for name in ("LockScreenUi.qml", "MangoClock.qml", "MangoWifi.qml", "MangoStatus.qml", "MangoBattery.qml", "MangoCellular.qml", "MangoFingerprint.qml", "MangoPasswordField.qml"):
    shutil.copy(OURS / name, LOCK / name)
patch(LOCK / "config.xml", [
    ("clock settings", '''    <entry name="showMediaControls" type="Bool">''', '''    <!-- MangoOS: the lock screen clock (System Settings > Wallpaper > Clock Appearance). -->
    <entry name="clockStyle" type="Int">
      <default>0</default>
    </entry>
    <entry name="clockWeight" type="Int">
      <default>700</default>
    </entry>
    <!-- MangoOS: System Settings > Lock Screen. -->
    <entry name="showUserNameAndPhoto" type="Bool">
      <default>true</default>
    </entry>
    <entry name="showLockMessage" type="Bool">
      <default>false</default>
    </entry>
    <entry name="lockMessage" type="String">
      <default></default>
    </entry>
    <entry name="showMediaControls" type="Bool">'''),
])
qmldir = LOCK / "qmldir"
for name in ("MangoClock", "MangoFingerprint", "MangoPasswordField"):
    if name not in qmldir.read_text():
        with qmldir.open("a") as f:
            f.write(f"{name} 1.0 {name}.qml\n")
print("==> MangoOS lock screen applied")
