#!/usr/bin/python3 -I
# SPDX-License-Identifier: GPL-3.0-or-later
"""Make the MangoOS badge (About This Computer's): the logo on a dark disc,
13/16 of it, as one SVG, for icons that take a single picture (About
Recovery). Run at build time from desktop/branding/mangoos-logo.svg:

    make-badge.py LOGO.svg OUT.svg
"""
import re
import sys

logo, out = sys.argv[1:3]
text = open(logo, encoding="utf-8").read()
view = re.search(r'viewBox="0 0 ([\d.]+) ([\d.]+)"', text)
w, h = float(view[1]), float(view[2])
inner = text[text.index(">", text.index("<svg")) + 1:text.rindex("</svg>")]
scale = 13 / 16
open(out, "w", encoding="utf-8").write(
    f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 {w:g} {h:g}" width="512" height="512">\n'
    "  <!-- The MangoOS badge: made from mangoos-logo.svg by make-badge.py. -->\n"
    f'  <circle cx="{w / 2:g}" cy="{h / 2:g}" r="{min(w, h) / 2:g}" fill="#1c1c1e"/>\n'
    f'  <g transform="translate({w * (1 - scale) / 2:g} {h * (1 - scale) / 2:g}) scale({scale:g})">{inner}</g>\n'
    "</svg>\n")
