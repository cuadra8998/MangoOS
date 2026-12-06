#!/usr/bin/env bash
# Run the Tahoe installer's per-user part on a machine booted into the
# bazzite-tahoe image.
#
# The image already contains Tahoe's /usr components. The installer still
# copies those files into /usr itself, so /usr is unlocked with a *temporary*
# overlay first (rpm-ostree usroverlay): those copies are discarded at the
# next reboot, leaving the identical files baked into the image.
set -euo pipefail

IMAGE_SRC=/usr/share/mac-tahoe-liquid-kde-src
CHECKOUT="$HOME/macos-tahoe-liquid-kde"

if [[ ! -d "$IMAGE_SRC" ]]; then
    echo "This system is not running the bazzite-tahoe image ($IMAGE_SRC missing)." >&2
    exit 1
fi

# The image keeps Tahoe's source (patched, without Apple's files or git
# history) in $IMAGE_SRC. Copy it to a checkout the installer can write to,
# keeping the user's own saved options.
echo "==> Copying the image's Tahoe source to $CHECKOUT"
mkdir -p "$CHECKOUT"
rsync -a --delete --exclude features.json --exclude /build/ "$IMAGE_SRC/" "$CHECKOUT/"
chmod -R u+w "$CHECKOUT"

# MangoOS's fixes to the Tahoe installer (see desktop/patches.py in the repo).
PATCHES=/usr/share/mangoos/patches.py
[[ -f "$PATCHES" ]] || PATCHES="$(dirname "$(realpath "$0")")/desktop/patches.py"
python3 "$PATCHES" "$CHECKOUT/src"
HOME="$(realpath "$HOME")"
export HOME

if ! findmnt -n /usr -o OPTIONS | grep -q '\brw\b'; then
    echo "==> Temporarily unlocking /usr until the next reboot (needs your password)"
    sudo rpm-ostree usroverlay
fi

echo "==> Starting the Tahoe installer (choose Express)"
cd "$CHECKOUT"
export MAC_TAHOE_NO_UPDATE_CHECK=true
./installer "$@"

# MangoOS's own touches on top of Tahoe.
RENAME=/usr/share/mangoos/rename-apps.sh
[[ -f "$RENAME" ]] || RENAME="$(dirname "$(realpath "$0")")/desktop/rename-apps.sh"
echo "==> Showing apps under their macOS names"
bash "$RENAME" || true

FONTS=/usr/share/mangoos/font-rendering.sh
[[ -f "$FONTS" ]] || FONTS="$(dirname "$(realpath "$0")")/desktop/font-rendering.sh"
echo "==> Rendering text like macOS (grayscale, unhinted)"
bash "$FONTS" || true

SPOT=/usr/share/mangoos/add-spotlight.sh
[[ -f "$SPOT" ]] || SPOT="$(dirname "$(realpath "$0")")/desktop/add-spotlight.sh"
echo "==> Adding Spotlight to the menu bar"
bash "$SPOT" || true

# MangoOS's Finder opens folders (Nautilus stays installed as a helper).
if command -v mangoos-finder >/dev/null; then
    echo "==> Making Finder the default file manager"
    xdg-mime default org.mangoos.Finder.desktop inode/directory
fi

# The MangoOS Dock replaces Tahoe's Plasma dock panel (when it's installed).
if command -v mangoos-dock >/dev/null; then
    HANDOVER=/usr/share/mangoos/dock-handover.sh
    [[ -f "$HANDOVER" ]] || HANDOVER="$(dirname "$(realpath "$0")")/desktop/dock-handover.sh"
    bash "$HANDOVER" || true
fi

if [[ -f /usr/lib64/qt6/plugins/kwin/effects/plugins/mangoos_genie.so ]]; then
    echo "==> Using the MangoOS Genie minimize effect"
    kwriteconfig6 --file kwinrc --group Plugins --key magiclampEnabled false
    kwriteconfig6 --file kwinrc --group Plugins --key squashEnabled false
    kwriteconfig6 --file kwinrc --group Plugins --key mangoos_genieEnabled true
    # macOS 26: the whole Genie takes about 0.4 s.
    kwriteconfig6 --file kwinrc --group Effect-mangoos_genie --key AnimationDuration 400
    dbus-send --session --type=method_call --dest=org.kde.KWin /KWin org.kde.KWin.reconfigure || true
fi

echo
echo "Done. Reboot when the installer finishes: the temporary /usr overlay is"
echo "dropped and the image's own copy of the components takes over."
