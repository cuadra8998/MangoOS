#!/usr/bin/env python3
"""Move what Tahoe's installer steps wrote into the image build's throwaway
HOME (see system-install.py) into the system, so every user gets it:

  ~/.local/share/<x>      -> /usr/share/<x>   (widgets, icons, themes, ...)
  ~/.themes               -> /usr/share/themes
  ~/.local/bin            -> /usr/bin
  ~/.local/lib/qt6        -> /usr/lib64/qt6
  ~/.config/Kvantum/<t>   -> /usr/share/Kvantum/<t>  (kvantum.kvconfig -> /etc/xdg/Kvantum)
  ~/.config/autostart     -> /etc/xdg/autostart
  ~/.config/systemd/user  -> /usr/lib/systemd/user   (enabled for every user)
  ~/.config/plasma-workspace -> /etc/xdg/plasma-workspace  (login environment)

Paths that pointed into the throwaway HOME are rewritten to the system ones.
Settings files (~/.config/*rc) are not copied here; MangoOS's defaults for
new users are set separately.

Usage: promote-home.py HOME [ROOT]   (ROOT defaults to /, for testing)
"""
import os
import pathlib
import shutil
import subprocess
import sys

HOME = pathlib.Path(sys.argv[1]).resolve()
ROOT = pathlib.Path(sys.argv[2] if len(sys.argv) > 2 else "/")

MOVES = [
    (".local/share/plasma", "usr/share/plasma"),
    (".local/share/icons", "usr/share/icons"),
    (".local/share/aurorae", "usr/share/aurorae"),
    (".local/share/color-schemes", "usr/share/color-schemes"),
    (".local/share/kwin", "usr/share/kwin"),
    (".local/share/applications", "usr/share/applications"),
    (".local/share/kconf_update", "usr/share/kconf_update"),
    (".local/share/mac-tahoe-liquid-kde", "usr/share/mac-tahoe-liquid-kde"),
    (".local/share/konsole", "usr/share/konsole"),
    (".themes", "usr/share/themes"),
    (".local/bin", "usr/bin"),
    (".local/lib/qt6", "usr/lib64/qt6"),
    (".config/autostart", "etc/xdg/autostart"),
    (".config/systemd/user", "usr/lib/systemd/user"),
    # Login environment (GTK apps' menus in the menu bar).
    (".config/plasma-workspace", "etc/xdg/plasma-workspace"),
]
# Home paths inside promoted files, and what they become.
REWRITES = [
    (f"{HOME}/.local/bin", "/usr/bin"),
    (f"{HOME}/.local/share", "/usr/share"),
    ("%h/.local/bin", "/usr/bin"),
]


def rewrite(path: pathlib.Path) -> None:
    if path.is_symlink() or not path.is_file() or path.stat().st_size > 8 * 1024 * 1024:
        return
    try:
        text = path.read_text()
    except (UnicodeDecodeError, OSError):
        return
    new = text
    for old, repl in REWRITES:
        new = new.replace(old, repl)
    if new != text:
        path.write_text(new)
        print(f"   rewrote paths in {path}")


def merge(src: pathlib.Path, dest: pathlib.Path) -> int:
    """Copy src's tree into dest (files replace files), rewriting paths."""
    count = 0
    for item in sorted(src.rglob("*")):
        if item.is_dir() and not item.is_symlink():
            continue
        target = dest / item.relative_to(src)
        target.parent.mkdir(parents=True, exist_ok=True)
        if target.is_symlink() or target.is_file():
            target.unlink()
        elif target.is_dir():
            shutil.rmtree(target)
        if item.is_symlink():
            link = os.readlink(item)
            target.symlink_to(link.replace(str(HOME) + "/.local/share", "/usr/share")
                                  .replace(str(HOME) + "/.local/bin", "/usr/bin"))
        else:
            shutil.copy2(item, target)
            rewrite(target)
        count += 1
    return count


def main() -> int:
    for rel, dest in MOVES:
        src = HOME / rel
        if not src.exists():
            continue
        n = merge(src, ROOT / dest)
        print(f"==> {rel} -> /{dest} ({n} files)")

    # Kvantum: themes to /usr/share/Kvantum, the chosen theme as the default.
    kv = HOME / ".config/Kvantum"
    if kv.is_dir():
        for theme in kv.iterdir():
            if theme.is_dir():
                n = merge(theme, ROOT / "usr/share/Kvantum" / theme.name)
                print(f"==> Kvantum theme {theme.name} ({n} files)")
        if (kv / "kvantum.kvconfig").is_file():
            target = ROOT / "etc/xdg/Kvantum/kvantum.kvconfig"
            target.parent.mkdir(parents=True, exist_ok=True)
            shutil.copy2(kv / "kvantum.kvconfig", target)
            print("==> Kvantum default theme -> /etc/xdg/Kvantum/kvantum.kvconfig")

    # User services the installer meant to switch on: switch them on for everyone.
    units = HOME / ".config/systemd/user"
    if units.is_dir() and ROOT == pathlib.Path("/"):
        for unit in sorted(units.glob("*.timer")):
            subprocess.run(["systemctl", "--global", "enable", unit.name], check=True)
            print(f"==> enabled for every user: {unit.name}")

    leftovers = sorted(p.name for p in (HOME / ".config").iterdir()
                       if p.name not in ("Kvantum", "autostart", "systemd", "plasma-workspace")) if (HOME / ".config").is_dir() else []
    print("==> settings left for MangoOS's defaults:", ", ".join(leftovers) or "none")
    return 0


if __name__ == "__main__":
    sys.exit(main())
