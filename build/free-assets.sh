#!/usr/bin/env bash
# MangoOS ships no Apple files. This installs MangoOS's free replacements and
# strips Apple's from the Tahoe source the image keeps (Tahoe's settings app
# runs from it):
#   - fonts: Inter (rsms-inter-fonts, installed with the packages) stands in
#     for SF Pro, and Adwaita Mono for SF Mono, by name (fontconfig)
#   - wallpapers: MangoOS's own four, the Golden Gate photo (free to use),
#     plus Tahoe's free ones; Golden Gate is the default: new users' desktop, Setup's
#     background, and the lock and login screens
#   - sounds: the MangoOS sound theme (original), the default
#   - Tahoe's SF Pro fonts, Apple wallpapers, Apple sounds and its git
#     history (which holds copies of them) are removed
set -euo pipefail

SRC="$1"
OURS=/usr/share/mangoos
OFFLINE="$SRC/src/offline"

echo "==> Free fonts: SF Pro -> Inter, SF Mono -> Adwaita Mono"
install -Dm644 "$OURS/fonts/45-mangoos-free-fonts.conf" /etc/fonts/conf.d/45-mangoos-free-fonts.conf
fc-cache -s >/dev/null 2>&1 || true
fc-match "SF Pro Text" | grep -q Inter
# Grayscale smoothing for Qt Quick text too (no colour fringes).
install -Dm644 "$OURS/fonts/50-mangoos-text.conf" /usr/lib/environment.d/50-mangoos-text.conf

echo "==> MangoOS wallpapers"
for wp in "$OURS"/wallpapers/MangoOS-*/; do
    cp -a "$wp" /usr/share/wallpapers/
done
# Tahoe's free wallpapers (CC0 / public domain) for everyone.
for wp in "$OFFLINE"/wallpapers/*/; do
    if ! grep -q "Apple Inc" "$wp/metadata.json" 2>/dev/null; then
        cp -a "$wp" /usr/share/wallpapers/
        echo "   free wallpaper: $(basename "$wp")"
    fi
done
test -f /usr/share/wallpapers/MangoOS-Mango/contents/images_dark/3840x2160.jpg
test -f /usr/share/wallpapers/MangoOS-GoldenGate/contents/images/2000x1055.jpg
test -f /usr/share/wallpapers/MangoOS-SpiritedAway/contents/images/3840x2160.png

echo "==> MangoOS sound theme"
cp -a "$OURS/sounds/MangoOS" /usr/share/sounds/
test -f /usr/share/sounds/MangoOS/stereo/desktop-login.oga

echo "==> Removing Apple's files from the Tahoe source"
rm -f "$OFFLINE"/fonts/*.otf "$OFFLINE"/fonts/fonts.tar.xz
for wp in "$OFFLINE"/wallpapers/*/; do
    if grep -q "Apple Inc" "$wp/metadata.json" 2>/dev/null; then
        rm -rf "$wp"
    fi
done
rm -rf "$OFFLINE/sounds"
# Its git history holds copies of all of the above.
rm -rf "$SRC/.git"

# Nothing of Apple's may be left anywhere in the image.
if grep -rl "Apple Inc. wallpapers" /usr/share/wallpapers "$OFFLINE" 2>/dev/null | grep -q .; then
    echo "!! Apple wallpapers still present" >&2
    exit 1
fi
if find / -xdev \( -path /proc -o -path /sys \) -prune -o -iname 'SF-Pro*' -print 2>/dev/null | grep -q .; then
    echo "!! SF Pro fonts still present" >&2
    find / -xdev \( -path /proc -o -path /sys \) -prune -o -iname 'SF-Pro*' -print >&2
    exit 1
fi
echo "   no Apple fonts, wallpapers or sounds left"
