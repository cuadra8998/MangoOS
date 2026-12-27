// SPDX-License-Identifier: GPL-3.0-or-later
// A macOS 26 switch.
import QtQuick

Rectangle {
    id: toggle
    property bool checked: false
    width: 53; height: 22
    radius: height / 2
    color: checked ? "#2f7ff0" : (Theme.dark ? "#4a4a4a" : "#dcdcdc")
    Behavior on color { ColorAnimation { duration: 150 } }
    Rectangle {
        y: 2
        x: toggle.checked ? toggle.width - width - 2 : 2
        width: 34; height: 18; radius: 9
        color: Theme.dark && !toggle.checked ? "#e6e6e6" : "white"
        Behavior on x { NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }
    }
    TapHandler { onTapped: toggle.checked = !toggle.checked }
}
