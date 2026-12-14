// SPDX-License-Identifier: GPL-3.0-or-later
// Finder's colours for light and dark mode, following the system
// appearance: text, the window, raised surfaces (menus, popovers), the
// sidebar tint, and "wash" - a see-through overlay for hovers, borders and
// fills (white over dark, black over light).
pragma Singleton
import QtQuick
import org.kde.kirigami as Kirigami

Item {
    id: ink
    // The system appearance, live: Finder always runs, and apps don't
    // reload their palette, so Finder follows the appearance itself.
    property bool dark: host.darkAppearance()
    Connections { target: host; function onAppearanceChanged() { ink.dark = host.darkAppearance(); } }
    readonly property color text: dark ? "white" : "#1d1d1f"
    // macOS's system blue, for the current sidebar place (the colour scheme's
    // selection blue is darker and reads poorly on the dark sidebar).
    readonly property color accent: dark ? "#0a84ff" : "#007aff"
    readonly property color window: dark ? "#1e1e1f" : "#f6f6f6"
    readonly property color raised: dark ? "#2a2a2c" : "#ffffff"
    function wash(alpha) { return dark ? Qt.rgba(1, 1, 1, alpha) : Qt.rgba(0, 0, 0, alpha * 0.85); }
    // The translucent dark (or light) glass tint of sidebars and panels.
    function tint(alpha) { return dark ? Qt.rgba(0.17, 0.17, 0.18, alpha) : Qt.rgba(0.97, 0.97, 0.98, alpha); }
}
