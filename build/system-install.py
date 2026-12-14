#!/usr/bin/env python3
"""Run the Tahoe installer's own download/build/install phases for the
components that live in /usr, inside the image build.

Mirrors src/scripts/cli.py (_prepare_downloads, _run_builds_or_abort and the
install loop) restricted to SYSTEM_FEATURES. Anything those steps write for a
user (kwinrc, kdeglobals, ...) lands in a throwaway HOME and is discarded;
the desktop-side installer run writes the real per-user settings.
"""
import os
import sys
from pathlib import Path

SRC = Path(sys.argv[1]).resolve()
SYSTEM_FEATURES = ["kvantum", "plasmoids", "globalmenu", "acrylic_glass", "rounded_corners"]
# MangoOS installs these for everyone too: they run into the throwaway HOME
# and promote-home.py moves the result into /usr and /etc. Fonts, wallpapers
# and sounds are left out (Apple's; MangoOS ships free ones instead), and so
# is anything that needs a live session (layout, apply, portals...).
USER_FEATURES = ["color_schemes", "plasma_theme", "window_decorations", "gtk", "icons", "cursors",
                 "global_theme", "kconf_update", "clipboard", "theme_switch"]

home = Path("/tmp/tahoe-home")
(home / ".config").mkdir(parents=True, exist_ok=True)
(home / ".local/share").mkdir(parents=True, exist_ok=True)
os.environ.update({
    "HOME": str(home),
    "XDG_CONFIG_HOME": str(home / ".config"),
    "XDG_DATA_HOME": str(home / ".local/share"),
    "BUILD": "/tmp/tahoe-build",
    "MAC_TAHOE_NO_UPDATE_CHECK": "true",
})
os.chdir(SRC)
sys.dont_write_bytecode = True
sys.path.insert(0, str(SRC / "src" / "scripts"))

import cli  # noqa: E402
from log import errors  # noqa: E402
from step_runner import run_phase, step_has_phase, step_module  # noqa: E402

ALL = SYSTEM_FEATURES + USER_FEATURES
feat = {k: (k in ALL) for k in cli.ALL_FEATURES}
feat["theme_mode"] = "auto"
cli.export_env(feat)

ordered = [f for f in cli.INSTALL_ORDER if f in ALL] + [f for f in ALL if f not in cli.INSTALL_ORDER]
missing = set(ALL) - set(ordered)
if missing:
    sys.exit(f"features not in INSTALL_ORDER: {sorted(missing)}")


def die(msg: str) -> None:
    print(f"\n!! {msg}", file=sys.stderr)
    for e in errors:
        print(f"   error: {e}", file=sys.stderr)
    sys.exit(1)


print("== download phase")
for f in ordered:
    if step_has_phase(f, "download"):
        ok = run_phase(f, "download")
        probe = getattr(step_module(f), "download_ready", None)
        if not ok or (callable(probe) and not probe()):
            die(f"download failed: {f}")

print("== build phase")
for f in ordered:
    if not step_has_phase(f, "build"):
        continue
    if not run_phase(f, "build"):
        die(f"build failed: {f}")
    artifacts = getattr(step_module(f), "build_artifacts", None)
    if callable(artifacts):
        gone = [str(p) for p in artifacts() if not Path(p).exists()]
        if gone:
            die(f"build artefacts missing for {f}: {gone}")

# Errors that only mean "there is no running desktop session to poke": the
# image build has no KWin/plasmashell/D-Bus session. The desktop-side
# installer run performs these live steps for real.
import re  # noqa: E402

LIVE_SESSION_ONLY = re.compile(
    r"live (unload|reload|load)|could not be (verified|loaded|reloaded|unloaded)"
    r"|running KWin|log out and back in|D-?Bus|qdbus|plasmashell"
    # OLED care and the theme switcher try to switch on their user timers;
    # MangoOS enables those for every user (promote-home.py) instead.
    r"|scheduler could not be enabled|systemctl --user"
    # The clipboard step installs, then waits for its user service to start.
    r"|service did not become ready",
    re.IGNORECASE,
)

print("== install phase")
for f in ordered:
    before = len(errors)
    if run_phase(f, "install"):
        continue
    new = [str(e) for e in errors[before:]]
    if new and all(LIVE_SESSION_ONLY.search(e) for e in new):
        print(f"   note: {f}: ignoring live-session-only errors in image build: {new}")
        continue
    die(f"install failed: {f}")

print("== done; errors recorded:", len(errors))
for e in errors:
    print("   error:", e)
