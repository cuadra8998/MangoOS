// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick
import org.kde.kirigami as Kirigami

Kirigami.Page {
    id: page
    // The window's body shows through (macOS's wallpaper tinting in dark mode).
    background: null
    property string message
    Kirigami.PlaceholderMessage {
        anchors.centerIn: parent
        width: parent.width - Kirigami.Units.gridUnit * 4
        icon.name: "dialog-information"
        text: i18n("This page isn't available")
        explanation: page.message
    }
}
