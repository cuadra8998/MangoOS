#!/usr/bin/env bash
# MangoOS for every new user from the first frame: the defaults KDE reads
# when a user has no settings of their own (/etc/xdg), the menu-bar layout
# Plasma builds on a new account, and none of Bazzite's first-run extras.
# A user's own settings (~/.config) always win. Runs at image build, after
# Tahoe's pieces are installed system-wide.
set -euo pipefail

SRC="$1"
OURS=/usr/share/mangoos
HERE="$(cd "$(dirname "$0")" && pwd)"
MERGE="python3 $HERE/merge-kconfig.py"
OFFLINE="$SRC/src/offline"

echo "==> KDE defaults: Tahoe's look, Inter, MangoOS sounds, no splash, Genie"
# Colours come from the colour scheme's groups in kdeglobals, not its name.
$MERGE /etc/xdg/kdeglobals /usr/share/color-schemes/MacTahoeLiquidKdeLight.colors "$OURS/defaults/kdeglobals"
for rc in kwinrc ksplashrc kcminputrc plasmarc spectacle.notifyrc; do
    $MERGE "/etc/xdg/$rc" "$OURS/defaults/$rc"
done
grep -q '^LookAndFeelPackage=org.kde.mac-tahoe-liquid-kde.light' /etc/xdg/kdeglobals
grep -q '^Theme=MangoOS' /etc/xdg/kdeglobals
if grep -q 'Noto Sans' /etc/xdg/kdeglobals; then echo '!! Bazzite fonts left' >&2; exit 1; fi

echo "==> Lock screen wallpaper and About: MangoOS"
cat > /tmp/mangoos-lock.rc <<'EOF'
[Greeter][Wallpaper][org.kde.image][General]
Image=/usr/share/wallpapers/MangoOS-SpiritedAway/
PreviewImage=/usr/share/wallpapers/MangoOS-SpiritedAway/contents/images/1920x1080.png
EOF
$MERGE /etc/xdg/kscreenlockerrc /tmp/mangoos-lock.rc
cat > /tmp/mangoos-about.rc <<'EOF'
[General]
LogoPath=/usr/share/mangoos/branding/mangoos-logo.svg
Name=MangoOS
Website=https://github.com/cuadra8998/MangoOS
Variant=
EOF
$MERGE /etc/xdg/kcm-about-distrorc /tmp/mangoos-about.rc
rm -f /tmp/mangoos-lock.rc /tmp/mangoos-about.rc

echo "==> New accounts' desktop: the MangoOS menu bar, no Plasma dock"
for lnf in org.kde.mac-tahoe-liquid-kde.dark org.kde.mac-tahoe-liquid-kde.light; do
    install -Dm644 "$OURS/layout/org.kde.plasma.desktop-layout.js" \
        "/usr/share/plasma/look-and-feel/$lnf/contents/layouts/org.kde.plasma.desktop-layout.js"
done
grep -q "MangoOS" /usr/share/plasma/look-and-feel/org.kde.mac-tahoe-liquid-kde.dark/contents/layouts/org.kde.plasma.desktop-layout.js
# Applying the look writes its defaults for the user; it has no splash, so
# say so (otherwise KDE falls back to a generic one at login).
for lnf in org.kde.mac-tahoe-liquid-kde.dark org.kde.mac-tahoe-liquid-kde.light; do
    defaults="/usr/share/plasma/look-and-feel/$lnf/contents/defaults"
    grep -q '^\[ksplashrc\]' "$defaults" || printf '\n[ksplashrc][KSplash]\nEngine=none\nTheme=None\n' >> "$defaults"
done
grep -q 'Engine=none' /usr/share/plasma/look-and-feel/org.kde.mac-tahoe-liquid-kde.dark/contents/defaults

echo "==> Menu bar glass (Panel Colorizer) and Control Center's transition"
if [[ ! -d /usr/share/plasma/plasmoids/luisbocanegra.panel.colorizer ]]; then
    cp -r "$OFFLINE/plasmoids/luisbocanegra.panel.colorizer" /usr/share/plasma/plasmoids/
fi
test -f /usr/share/plasma/plasmoids/luisbocanegra.panel.colorizer/metadata.json
mkdir -p /usr/share/kwin/effects
rm -rf /usr/share/kwin/effects/mttkde_controlcenter_transition
cp -r "$OFFLINE/kwin-effects/controlcenter-transition" /usr/share/kwin/effects/mttkde_controlcenter_transition
test -f /usr/share/kwin/effects/mttkde_controlcenter_transition/metadata.json
# Every widget the layout uses must be installed.
for widget in org.kde.mac.tahoe.liquid.globalmenu org.kde.mac-tahoe-liquid-kde.notifications \
        org.kde.mac-tahoe-liquid-kde.bluetooth org.kde.mac-tahoe-liquid-kde.wifi \
        org.kde.mac-tahoe-liquid-kde.battery org.mangoos.spotlight \
        org.kde.mac-tahoe-liquid-kde.controlcenter org.kde.mac-tahoe-liquid-kde.launcher; do
    # A widget is a package folder or, compiled, a plugin.
    test -f "/usr/share/plasma/plasmoids/$widget/metadata.json" || test -f "/usr/lib64/qt6/plugins/plasma/applets/$widget.so" \
        || { echo "!! missing widget $widget" >&2; exit 1; }
done

echo "==> New accounts start with the Tahoe Kvantum theme"
# The MacTahoe widget style draws through Kvantum, which reads its theme only
# from the account's own settings: without it, square boxed buttons until
# the appearance is first changed (2026-12-30).
mkdir -p /etc/skel/.config/Kvantum
printf '[General]\ntheme=mac-tahoe-liquid-kde\n' > /etc/skel/.config/Kvantum/kvantum.kvconfig

echo "==> No Bazzite Portal or announcements on first login"
rm -f /etc/skel/.config/autostart/bazzite-portal.desktop /etc/xdg/autostart/bazzite-announcement.desktop
