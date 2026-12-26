#!/usr/bin/python3 -I
"""Turn sound files copied from your own Mac into a personal sound theme.

MangoOS ships no Apple files. This only converts files you copy yourself from
a Mac you own; the theme lands in your home folder (not the system, not the
MangoOS repo) and every sound it can't find falls back to MangoOS's own.

  mangoos-import-mac-sounds FOLDER [--alert NAME] [--use]

FOLDER can hold the files in any layout, e.g. copies of these Mac folders:
  /System/Library/Sounds
  /System/Library/Components/CoreAudio.component/Contents/SharedSupport/SystemSounds
  /System/Library/CoreServices/PowerChime.app/Contents/Resources
  /System/Library/LoginPlugins/BezelServices.loginPlugin/Contents/Resources
  /System/Applications/Mail.app/Contents/Resources            (New Mail)
  /System/Applications/Messages.app/Contents/Resources        (message sounds)

--alert NAME  the alert sound for beeps and dialogs, as in macOS's Sound
              settings (Tink, Boop, Funk, ...; default: Tink)
--use         switch to the new theme right away (System Settings > Sound
              lists it either way, as "Mac (your own files)")
"""
from __future__ import annotations

import argparse
import shutil
import subprocess
import sys
from pathlib import Path

THEME = "MangoOS-Mac"
OUT = Path.home() / ".local/share/sounds" / THEME

# Theme sound -> the Mac's file names (first one found wins). "ALERT" is the
# chosen alert sound: macOS plays it for every beep and alert.
MAP: dict[str, list[str]] = {
    "bell": ["ALERT"], "bell-window-system": ["ALERT"], "theme-demo": ["ALERT"],
    "dialog-warning": ["ALERT"], "dialog-warning-auth": ["ALERT"], "dialog-error": ["ALERT"],
    "dialog-error-serious": ["ALERT"], "dialog-error-critical": ["ALERT"],
    "dialog-information": ["ALERT"], "dialog-question": ["ALERT"],
    "window-attention": ["ALERT"], "window-question": ["ALERT"], "message-attention": ["ALERT"],
    "completion-fail": ["ALERT"],
    "audio-volume-change": ["volume.aiff"],
    "screen-capture": ["Screen Capture.aif", "Grab.aif", "Shutter.aif"],
    "camera-shutter": ["Screen Capture.aif", "Grab.aif", "Shutter.aif"],
    "mangoos-recording-start": ["begin_record.caf"],
    "mangoos-recording-stop": ["end_record.caf"],
    "trash-empty": ["empty trash.aif"],
    "mangoos-move-to-trash": ["move to trash.aif"],
    "mangoos-dock-drag-to-trash": ["drag to trash.aif", "move to trash.aif"],
    "mangoos-dock-poof": ["poof item off dock.aif"],
    "device-added": ["Volume Mount.aif"],
    "device-removed": ["Volume Unmount.aif"],
    "power-plug": ["connect_power.aif"],
    "complete-media-burn": ["burn complete.aif"],
    "complete-media-error": ["burn failed.aif"],
    "mangoos-localdrop-invite": ["AirDrop Invite.caf", "AirDrop Invitation.caf"],
    "message-new-email": ["New Mail.aiff", "new mail.aiff"],
    "message-new-instant": ["Received Message.caf", "ReceivedMessage.caf"],
    "message-sent-instant": ["Sent Message.caf", "SentMessage.caf"],
}
EXTS = {".aif", ".aiff", ".caf", ".m4a", ".m4r", ".wav", ".mp3"}


def main() -> int:
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("folder", type=Path)
    ap.add_argument("--alert", default="Tink")
    ap.add_argument("--use", action="store_true")
    args = ap.parse_args()
    if not args.folder.is_dir():
        sys.exit(f"Not a folder: {args.folder}")
    if not shutil.which("ffmpeg"):
        sys.exit("ffmpeg is needed")

    files = {p.name.lower(): p for p in args.folder.rglob("*") if p.is_file() and p.suffix.lower() in EXTS}
    alert = next((files[k] for k in files if Path(k).stem == args.alert.lower()), None)
    if alert is None:
        print(f"Alert sound '{args.alert}' not found; beeps keep MangoOS's.")

    stereo = OUT / "stereo"
    if OUT.exists():
        shutil.rmtree(OUT)
    stereo.mkdir(parents=True)
    found, missing = [], []
    for name, candidates in MAP.items():
        src = None
        for c in candidates:
            src = alert if c == "ALERT" else files.get(c.lower())
            if src:
                break
        if not src:
            missing.append(name)
            continue
        subprocess.run(["ffmpeg", "-v", "error", "-y", "-i", str(src), "-ar", "48000", "-ac", "2",
                        "-c:a", "libvorbis", "-q:a", "7", str(stereo / f"{name}.oga")], check=True)
        found.append(f"{name} <- {src.name}")

    (OUT / "index.theme").write_text(
        "[Sound Theme]\nName=Mac (your own files)\n"
        "Comment=Converted from your own Mac's sounds; personal use, not part of MangoOS\n"
        "Inherits=MangoOS\nDirectories=stereo\n\n[stereo]\nOutputProfile=stereo\n")
    print(f"Theme written to {OUT}\n")
    print("From your files:\n  " + "\n  ".join(found) if found else "No Mac sounds found.")
    if missing:
        print("\nMangoOS's own (not in your files):\n  " + ", ".join(missing))
    if args.use:
        subprocess.run(["kwriteconfig6", "--notify", "--file", "kdeglobals", "--group", "Sounds", "--key", "Theme", THEME], check=False)
        print("\nNow using it.")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
