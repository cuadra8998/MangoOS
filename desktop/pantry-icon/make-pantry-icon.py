#!/usr/bin/python3 -I
"""Pantry's icon: each Tahoe style's Finder icon with Finder eating a mango.

For every MacTahoeLiquidKde-Icons* theme that draws Finder
(apps/256/system-file-manager), lays mango-bite.svg over it and saves
org.mangoos.Pantry.png beside it, so Pantry's icon follows the style picked
in System Settings (Default, Dark, Clear, Glass, light and dark). Themes
without their own Finder inherit one that has it. The Default style's goes
in hicolor too, for anything outside Tahoe's themes.

    make-pantry-icon.py ICONS_DIR      (/usr/share/icons at image build)
"""
import subprocess
import sys
import tempfile
from pathlib import Path

from PIL import Image

HERE = Path(__file__).resolve().parent
NAME = "org.mangoos.Pantry"
SIZE = 256


def render_svg(svg: Path, size: int) -> Image.Image:
    with tempfile.NamedTemporaryFile(suffix=".png") as out:
        subprocess.run(["rsvg-convert", "-w", str(size), "-h", str(size), str(svg), "-o", out.name], check=True)
        return Image.open(out.name).convert("RGBA")


def main() -> int:
    icons = Path(sys.argv[1] if len(sys.argv) > 1 else "/usr/share/icons")
    # Drawn at 4x, then made smaller: smooth edges at 256.
    overlay = render_svg(HERE / "mango-bite.svg", SIZE * 4).resize((SIZE, SIZE), Image.LANCZOS)
    made = 0
    default = None
    for theme in sorted(icons.glob("MacTahoeLiquidKde-Icons*")):
        apps = theme / "apps" / str(SIZE)
        finder = next((p for p in (apps / "system-file-manager.png", apps / "system-file-manager.svg") if p.exists()), None)
        if finder is None:
            continue
        base = render_svg(finder, SIZE) if finder.suffix == ".svg" else Image.open(finder).convert("RGBA")
        if base.size != (SIZE, SIZE):
            base = base.resize((SIZE, SIZE), Image.LANCZOS)
        base.alpha_composite(overlay)
        base.save(apps / f"{NAME}.png")
        made += 1
        if theme.name == "MacTahoeLiquidKde-Icons-Regular-Light":
            default = base
    if default is not None:
        out = icons / "hicolor" / f"{SIZE}x{SIZE}" / "apps"
        out.mkdir(parents=True, exist_ok=True)
        default.save(out / f"{NAME}.png")
    print(f"Pantry's icon: {made} styles")
    return 0 if made and default is not None else 1


if __name__ == "__main__":
    sys.exit(main())
