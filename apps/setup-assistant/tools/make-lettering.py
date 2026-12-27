#!/usr/bin/python3 -I
# SPDX-License-Identifier: GPL-3.0-or-later
"""Make Setup Assistant's handwritten words (hello, welcome...).

Reads the Hershey Script 1-stroke SVG font (HersheyScript1.svg, from
Inkscape's Hershey Text extension), joins each word's letters into a few
continuous pen strokes, smooths them into curves and writes
qml/Lettering.js: for every word its size and strokes (SVG path data, in
points, with their lengths, so they can be drawn as if written).

    tools/make-lettering.py /path/to/HersheyScript1.svg
"""
import json
import math
import re
import sys
import xml.etree.ElementTree as ET
from pathlib import Path

HERE = Path(__file__).resolve().parent
OUT = HERE.parent / "qml" / "Lettering.js"

# The words: hello in the languages Hershey's letters can write, as macOS
# cycles them, and welcome. (Hershey Script has no accents or other scripts.)
WORDS = ["hello", "hola", "bonjour", "ciao", "hallo", "hej", "salut", "ahoj", "merhaba", "aloha", "welcome"]

ASCENDER = 90.0      # points from the baseline to the top of an h (as macOS)
UNITS = 662.0        # Hershey Script's h height
SLANT = 0.06         # extra lean over Hershey's, as macOS's (measured on its hello)
STRETCH = 1.185      # macOS's letters are rounder and wider than Hershey's
XHEIGHT = 0.58       # x-height over ascender (Hershey's is 0.43; macOS's is fuller)
STEP = 0.5           # resampling step (points)
SIGMA = 3.0          # smoothing width (points; an h is 90 tall)
CORNER = 80.0        # sharper turns than this stay corners (degrees)
SPACING = 4.0        # points kept along a smoothed stroke (points)
JOIN = 40.0          # letters whose pen ends meet within this join up (font units)


def glyphs(font: Path) -> dict:
    out = {}
    for g in ET.parse(font).getroot().iter("{http://www.w3.org/2000/svg}glyph"):
        ch = g.get("unicode")
        if ch is None or len(ch) != 1:
            continue
        strokes, cur = [], None
        for cmd, x, y in re.findall(r"([ML])\s*([-\d.]+)\s+([-\d.]+)", g.get("d", "")):
            p = (float(x), float(y))
            if cmd == "M":
                cur = [p]
                strokes.append(cur)
            else:
                cur.append(p)
        out[ch] = (float(g.get("horiz-adv-x", "0")), strokes)
    return out


def word_strokes(word: str, font: dict) -> list:
    strokes, x = [], 0.0
    for ch in word:
        adv, glyph = font[ch]
        for i, s in enumerate(glyph):
            pts = [(px + x, py) for px, py in s]
            # A letter's first stroke carries on from the last one's exit.
            if i == 0 and strokes and math.dist(strokes[-1][-1], pts[0]) < JOIN:
                end = strokes[-1].pop()
                mid = ((end[0] + pts[0][0]) / 2, (end[1] + pts[0][1]) / 2)
                strokes[-1].append(mid)
                strokes[-1].extend(pts[1:])
            else:
                strokes.append(pts)
        x += adv
    return strokes


def smooth(pts: list) -> list:
    """Centripetal Catmull-Rom through the points, as cubic Béziers."""
    if len(pts) < 3:
        return [(pts[0], pts[0], pts[-1], pts[-1])]
    p = [pts[0]] + pts + [pts[-1]]
    out = []
    for i in range(1, len(p) - 2):
        p0, p1, p2, p3 = p[i - 1], p[i], p[i + 1], p[i + 2]
        c1 = (p1[0] + (p2[0] - p0[0]) / 6, p1[1] + (p2[1] - p0[1]) / 6)
        c2 = (p2[0] - (p3[0] - p1[0]) / 6, p2[1] - (p3[1] - p1[1]) / 6)
        out.append((p1, c1, c2, p2))
    return out


def fair(pts: list) -> list:
    """Even out a stroke: Hershey's points are hand-digitised and wobble.
    Resample it, keep its real corners (where the pen turns sharply, as at
    the foot of an h), and smooth each run between them with a Gaussian,
    so the letters are drawn with clean, even curves."""
    # Resample every STEP units.
    res = [pts[0]]
    for a, b in zip(pts, pts[1:]):
        d = math.dist(a, b)
        n = max(1, int(d / STEP))
        res += [(a[0] + (b[0] - a[0]) * k / n, a[1] + (b[1] - a[1]) * k / n) for k in range(1, n + 1)]
    # Corners: the direction turns more than CORNER degrees across a few samples.
    w = 3
    corners = [0]
    for i in range(w, len(res) - w):
        ax, ay = res[i][0] - res[i - w][0], res[i][1] - res[i - w][1]
        bx, by = res[i + w][0] - res[i][0], res[i + w][1] - res[i][1]
        na, nb = math.hypot(ax, ay), math.hypot(bx, by)
        if na and nb:
            turn = math.degrees(math.acos(max(-1, min(1, (ax * bx + ay * by) / (na * nb)))))
            if turn > CORNER and i - corners[-1] > 2 * w:
                corners.append(i)
    corners.append(len(res) - 1)
    out = []
    radius = int(SIGMA * 2.5 / STEP)
    weights = [math.exp(-0.5 * (k * STEP / SIGMA) ** 2) for k in range(-radius, radius + 1)]
    for c0, c1 in zip(corners, corners[1:]):
        run = res[c0:c1 + 1]
        sm = []
        for i in range(len(run)):
            if i == 0 or i == len(run) - 1:
                sm.append(run[i]); continue
            # Shrink the window near the run's ends so the ends stay put.
            r = min(radius, i, len(run) - 1 - i)
            ws = weights[radius - r:radius + r + 1]
            tot = sum(ws)
            sm.append((sum(wk * run[i + k - r][0] for k, wk in enumerate(ws)) / tot,
                       sum(wk * run[i + k - r][1] for k, wk in enumerate(ws)) / tot))
        # Keep every few points: the curve through them is the stroke.
        keep = max(1, int(SPACING / STEP))
        dec = sm[::keep]
        if dec[-1] != sm[-1]:
            dec.append(sm[-1])
        out.append(dec)
    return out


def bezier_length(seg) -> float:
    a, b, c, d = seg
    prev, total = a, 0.0
    for k in range(1, 17):
        t = k / 16
        u = 1 - t
        q = (u**3 * a[0] + 3 * u * u * t * b[0] + 3 * u * t * t * c[0] + t**3 * d[0],
             u**3 * a[1] + 3 * u * u * t * b[1] + 3 * u * t * t * c[1] + t**3 * d[1])
        total += math.dist(prev, q)
        prev = q
    return total


def tall(y: float) -> float:
    """Raise the x-height smoothly: a monotone cubic through (0,0), (Hershey's
    x-height, XHEIGHT) and (1,1), in units of the ascender."""
    t, xh = y / UNITS, 284.0 / UNITS
    pts = [(0.0, 0.0, 1.25), (xh, XHEIGHT, 0.95), (1.0, 1.0, 0.55)]
    if t <= 0:
        return y * 1.25
    if t >= 1:
        return UNITS + (y - UNITS) * 0.55
    (t0, v0, m0), (t1, v1, m1) = (pts[0], pts[1]) if t <= xh else (pts[1], pts[2])
    h = t1 - t0
    u = (t - t0) / h
    v = ((2*u**3 - 3*u**2 + 1) * v0 + (u**3 - 2*u**2 + u) * h * m0
         + (-2*u**3 + 3*u**2) * v1 + (u**3 - u**2) * h * m1)
    return v * UNITS


def main() -> int:
    if len(sys.argv) != 2:
        print(__doc__.strip())
        return 2
    font = glyphs(Path(sys.argv[1]))
    scale = ASCENDER / UNITS
    words = {}
    for word in WORDS:
        strokes = [[(x, tall(y)) for x, y in st] for st in word_strokes(word, font)]
        xs = [p[0] for s in strokes for p in s]
        ys = [p[1] for s in strokes for p in s]
        pad = 14.0   # room for the tube's thickness, in points
        x0, y1 = min(xs), max(ys)
        out = []
        for s in strokes:
            # To points, y down, from the word's top left.
            pts = [((px - x0 + py * SLANT) * scale * STRETCH + pad, (y1 - py) * scale + pad) for px, py in s]
            segs = [seg for run in fair(pts) for seg in smooth(run)]
            d = "M %.1f %.1f " % segs[0][0] + " ".join(
                "C %.1f %.1f %.1f %.1f %.1f %.1f" % (b[0], b[1], c[0], c[1], e[0], e[1]) for _, b, c, e in segs)
            out.append({"d": d, "length": round(sum(bezier_length(g) for g in segs), 1)})
        words[word] = {
            "width": round((max(xs) - x0 + max(ys) * SLANT) * scale * STRETCH + 2 * pad, 1),
            "height": round((y1 - min(ys)) * scale + 2 * pad, 1),
            "baseline": round(y1 * scale + pad, 1),
            "strokes": out,
        }
    OUT.write_text(
        "// SPDX-License-Identifier: GPL-3.0-or-later\n"
        "// Generated by tools/make-lettering.py: Setup Assistant's handwritten words.\n"
        "//\n"
        "// Letters from the Hershey Fonts (Hershey Script 1-stroke):\n"
        "// - The Hershey Fonts were originally created by Dr. A. V. Hershey while\n"
        "//   working at the U. S. National Bureau of Standards.\n"
        "// - The format of the Font data in this distribution was originally\n"
        "//   created by James Hurt, Cognition, Inc., 900 Technology Park Drive,\n"
        "//   Billerica, MA 01821.\n"
        "// SVG font conversion by Windell H. Oskay, www.evilmadscientist.com.\n"
        ".pragma library\n\n"
        "var words = " + json.dumps(words, ensure_ascii=False, indent=1) + ";\n")
    print("wrote", OUT, ", ".join(f"{w} {v['width']:.0f}x{v['height']:.0f} ({len(v['strokes'])} strokes)" for w, v in words.items()))
    return 0


if __name__ == "__main__":
    sys.exit(main())
