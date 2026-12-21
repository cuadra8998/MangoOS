#!/usr/bin/env bash
# MangoOS has one app per job, built into the system: one System Settings,
# one Pantry, one Dock. Hide the duplicates the base image ships and send
# their entry points to MangoOS's apps. Runs at image build (as root).
set -euo pipefail

APPS=/usr/share/applications

# Duplicates of MangoOS's own apps, and developer tools that don't belong in
# a Mac's Applications. They stay installed (other parts of KDE use them).
HIDE=(
    systemsettings            # KDE System Settings -> MangoOS System Settings
    kdesystemsettings         # its second launcher
    org.kde.dolphin           # Dolphin -> Pantry
    org.gnome.Nautilus        # Files -> Pantry
    org.kde.kdebugsettings    # developer tool
    org.kde.kmenuedit         # menu editor (no menu to edit on MangoOS)
    kvantummanager            # theme engine tool; Appearance covers it
    org.kde.khelpcenter       # KDE's help browser
    org.kde.kinfocenter       # Info Center -> System Information (System Report…)
    io.github.rfrench3.bazzite-updater  # -> System Settings > General > Software Update
)
for id in "${HIDE[@]}"; do
    f="$APPS/$id.desktop"
    [[ -f "$f" ]] || { echo "MangoOS: $id.desktop not present, nothing to hide"; continue; }
    # One NoDisplay=true in the main section, whatever was there before.
    awk '
        /^\[/ { main = ($0 == "[Desktop Entry]") }
        main && /^NoDisplay=/ { next }
        { print }
        $0 == "[Desktop Entry]" { print "NoDisplay=true" }
    ' "$f" > "$f.new" && mv "$f.new" "$f"
    echo "==> Hidden: $id"
done

# "systemsettings <page>" (Plasma's and every app's "Configure…" links)
# opens MangoOS System Settings at that page. KDE's app stays for debugging.
if [[ -x /usr/bin/systemsettings ]] && ! grep -q "MangoOS" /usr/bin/systemsettings; then
    mkdir -p /usr/libexec/mangoos
    mv /usr/bin/systemsettings /usr/libexec/mangoos/kde-systemsettings
fi
cat > /usr/bin/systemsettings <<'WRAP'
#!/bin/sh
# MangoOS: System Settings is MangoOS's. "systemsettings [page]" opens that
# page there; KDE's own app is at /usr/libexec/mangoos/kde-systemsettings.
page=""
while [ $# -gt 0 ]; do
    case "$1" in
        --args) shift ;;            # value of --args, not a page
        -*) ;;
        *) [ -z "$page" ] && page="$1" ;;
    esac
    shift
done
exec /usr/bin/mangoos-system-settings ${page:+"$page"}
WRAP
chmod 755 /usr/bin/systemsettings
test -x /usr/libexec/mangoos/kde-systemsettings
