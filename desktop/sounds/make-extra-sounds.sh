#!/usr/bin/env bash
# The MangoOS sound theme's sounds for macOS's functions: a few of MangoOS's
# own sources (source/*.oga) under the freedesktop names the theme lacked,
# then everything make-extra-sounds.py synthesizes (see there). No Apple
# audio is used or sampled. GPL-3.0-or-later like the rest of the theme.
#
# Run from anywhere; writes into MangoOS/stereo next to this script.
set -euo pipefail
HERE="$(cd "$(dirname "$0")" && pwd)"
SRC="$HERE/source"
OUT="$HERE/MangoOS/stereo"

copy() { cp "$SRC/$1.oga" "$OUT/$2.oga"; }
copy marimba complete
copy mango message
copy plugin network-connectivity-established
copy unplug network-connectivity-lost
copy error suspend-error
rm -f "$OUT/mangoos-file-drop.oga"

exec python3 "$HERE/make-extra-sounds.py" "$@"
