#!/usr/bin/python3 -I
# SPDX-License-Identifier: GPL-3.0-or-later
"""Make Setup Assistant's maps from Natural Earth's land (public domain).

    tools/make-maps.py ne_50m_land.geojson ne_110m_land.geojson

Writes, in qml/icons/:
- worldmap-dark.svg, worldmap-light.svg: the Time Zone map, as macOS's:
  equirectangular, 1.645 pt a degree, 170 W round to 190 E (the far east
  wraps) and 83 N to 59 S, 593 x 234 pt, flat grey land.
- earth.svg: the Region symbol, Africa and Europe drawn as smooth lines on
  a globe.
"""
import json
import math
import sys
from pathlib import Path

ICONS = Path(__file__).resolve().parent.parent / "qml" / "icons"

# The Time Zone map.
SCALE = 1.645
WEST, NORTH = -170.3, 83.0
WIDTH, HEIGHT = 593, 234
LAND = {"dark": "#484848", "light": "#d3d3d3"}


def rings(path: Path):
    for feature in json.loads(path.read_text())["features"]:
        geom = feature["geometry"]
        polys = geom["coordinates"] if geom["type"] == "MultiPolygon" else [geom["coordinates"]]
        for poly in polys:
            yield from poly


def simplify(pts, tol):
    """Douglas-Peucker."""
    if len(pts) < 3:
        return pts
    a, b = pts[0], pts[-1]
    dx, dy = b[0] - a[0], b[1] - a[1]
    norm = math.hypot(dx, dy) or 1e-9
    far, index = -1.0, 0
    for i in range(1, len(pts) - 1):
        d = abs(dy * (pts[i][0] - a[0]) - dx * (pts[i][1] - a[1])) / norm if norm > 1e-9 else math.dist(pts[i], a)
        if d > far:
            far, index = d, i
    if far <= tol:
        return [a, b]
    return simplify(pts[:index + 1], tol)[:-1] + simplify(pts[index:], tol)


def worldmap(land: Path) -> None:
    paths = []
    for ring in rings(land):
        for shift in (0, 360):
            pts = [((lon + shift - WEST) * SCALE, (NORTH - lat) * SCALE) for lon, lat in ring]
            xs = [p[0] for p in pts]
            if max(xs) < 0 or min(xs) > WIDTH:
                continue
            pts = simplify(pts, 0.25)
            if len(pts) < 3:
                continue
            paths.append("M" + "L".join("%.1f %.1f" % p for p in pts) + "Z")
    d = "".join(paths)
    for mode, colour in LAND.items():
        (ICONS / f"worldmap-{mode}.svg").write_text(
            f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 {WIDTH} {HEIGHT}" width="{WIDTH}" height="{HEIGHT}">'
            f'<!-- Land from Natural Earth (public domain), drawn by tools/make-maps.py. -->'
            f'<path fill="{colour}" fill-rule="nonzero" d="{d}"/></svg>\n')


# The earth symbol.
CENTRE_LON, CENTRE_LAT = 20.0, 30.0
R = 37.5            # the globe's radius, in an 80 pt symbol
INSIDE = 0.97       # lines stop short of the rim
TOP = 52.0          # nothing north of the Mediterranean and Black Sea coasts
BLUE = "#0a6ef5"


def orthographic(lon, lat):
    l, p = math.radians(lon - CENTRE_LON), math.radians(lat)
    p0 = math.radians(CENTRE_LAT)
    cosc = math.sin(p0) * math.sin(p) + math.cos(p0) * math.cos(p) * math.cos(l)
    x = math.cos(p) * math.sin(l)
    y = math.cos(p0) * math.sin(p) - math.sin(p0) * math.cos(p) * math.cos(l)
    return x, -y, cosc > 0


def chaikin(pts, rounds=3, closed=False):
    for _ in range(rounds):
        out = [] if closed else [pts[0]]
        n = len(pts)
        for i in range(n if closed else n - 1):
            a, b = pts[i], pts[(i + 1) % n]
            out += [(0.75 * a[0] + 0.25 * b[0], 0.75 * a[1] + 0.25 * b[1]),
                    (0.25 * a[0] + 0.75 * b[0], 0.25 * a[1] + 0.75 * b[1])]
        if not closed:
            out.append(pts[-1])
        pts = out
    return pts


# Where Africa sits in macOS's symbol (80 pt): left, top, right, bottom.
AFRICA_BOX = (16.0, 29.0, 60.0, 66.0)


def africa_fit(land: Path):
    """The scale and offset that put Africa's outline in AFRICA_BOX."""
    pts = [orthographic(lon, lat)[:2] for ring in rings(land) for lon, lat in ring
           if -20 <= lon <= 52 and -36 <= lat <= 37.5 and not (lon > 33 and lat > 12)]
    xs, ys = [p[0] for p in pts], [p[1] for p in pts]
    l, t, r, b = AFRICA_BOX
    sx, sy = (r - l) / (max(xs) - min(xs)), (b - t) / (max(ys) - min(ys))
    return sx, sy, l - min(xs) * sx, t - min(ys) * sy


def simplify_by_region(run):
    out, chunk = [], [run[0]]
    for p in run[1:]:
        if p[2] != chunk[-1][2]:
            pts = simplify([q[:2] for q in chunk + [p]], 2.4 if chunk[-1][2] else 0.9)
            out += pts[:-1]
            chunk = [p]
        else:
            chunk.append(p)
    out += simplify([q[:2] for q in chunk], 2.4 if chunk[-1][2] else 0.9)
    return out


def earth(land: Path) -> None:
    sx, sy, ox, oy = africa_fit(land)
    lines = []
    for ring in rings(land):
        # Only the big land: Africa, Eurasia (and nothing under a few points).
        projected = []
        for lon, lat in ring:
            x, y, front = orthographic(lon, lat)
            projected.append((x * sx + ox, y * sy + oy, front and lon > -20, lat <= TOP, lat > 35))
        # Split into runs that are on the front and well inside the rim.
        run, runs = [], []
        for x, y, front, south, north in projected:
            if front and south and math.hypot(x - 40, y - 40) < R * INSIDE:
                run.append((x, y, north))
            elif run:
                runs.append(run)
                run = []
        if run:
            runs.append(run)
        closed = len(runs) == 1 and len(runs[0]) == len(projected)
        for r in runs:
            # Africa in detail; the coasts north of it only in outline, as macOS.
            r = simplify_by_region(r)
            span = max(math.dist(r[0], p) for p in r) if r else 0
            if len(r) < 3 or span < 12:
                continue
            r = chaikin(r, 2, closed)
            lines.append("M" + "L".join("%.2f %.2f" % p for p in r) + ("Z" if closed else ""))
    (ICONS / "earth.svg").write_text(
        f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 80 80" fill="none" stroke="{BLUE}" '
        f'stroke-width="3.7" stroke-linecap="round" stroke-linejoin="round">'
        f'<!-- Africa and Europe from Natural Earth (public domain), drawn by tools/make-maps.py. -->'
        f'<circle cx="40" cy="40" r="37.5"/><path d="{"".join(lines)}"/></svg>\n')


def main() -> int:
    if len(sys.argv) != 3:
        print(__doc__.strip())
        return 2
    worldmap(Path(sys.argv[1]))
    earth(Path(sys.argv[2]))
    for f in ("worldmap-dark.svg", "worldmap-light.svg", "earth.svg"):
        print(f, (ICONS / f).stat().st_size, "bytes")
    return 0


if __name__ == "__main__":
    sys.exit(main())
