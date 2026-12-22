// SPDX-License-Identifier: GPL-3.0-or-later
// Pantry's colours for light and dark mode, following the system
// appearance: text, the window, raised surfaces (menus, popovers), the
// sidebar tint, and "wash" - a see-through overlay for hovers, borders and
// fills (white over dark, black over light).
pragma Singleton
import QtQuick
import org.kde.kirigami as Kirigami

Item {
    id: ink
    // The system appearance, live: Pantry always runs, and apps don't
    // reload their palette, so Pantry follows the appearance itself.
    property bool dark: host.darkAppearance()
    // The accent chosen in System Settings, live; empty for Automatic.
    property string chosenAccent: host.accentColor()
    Connections {
        target: host
        function onAppearanceChanged() { ink.dark = host.darkAppearance(); }
        function onAccentChanged() { ink.chosenAccent = host.accentColor(); }
    }
    readonly property color text: dark ? "white" : "#1d1d1f"
    // The accent colour, for the current sidebar place and other accents
    // (the colour scheme's selection colour is a darker shade that reads
    // poorly on the dark sidebar). Automatic: macOS's system blue.
    readonly property color accent: chosenAccent !== "" ? chosenAccent : (dark ? "#0a84ff" : "#007aff")
    readonly property color window: dark ? "#1e1e1f" : "#f6f6f6"
    readonly property color raised: dark ? "#2a2a2c" : "#ffffff"
    function wash(alpha) { return dark ? Qt.rgba(1, 1, 1, alpha) : Qt.rgba(0, 0, 0, alpha * 0.85); }
    // The translucent dark (or light) glass tint of sidebars and panels.
    function tint(alpha) { return dark ? Qt.rgba(0.17, 0.17, 0.18, alpha) : Qt.rgba(0.97, 0.97, 0.98, alpha); }
}
