// SPDX-License-Identifier: GPL-3.0-or-later
// Select Your Country or Region.
import QtQuick
import ".."

Item {
    id: page
    signal next
    signal back
    anchors.fill: parent

    Panel {
        id: panel
        anchors.centerIn: parent
        icon: "earth"
        iconSize: 80
        title: qsTr("Select Your Country or Region")
        onBack: page.back()
        onNext: {
            const code = list.model[list.currentIndex].code;
            win.choose("region", code);
            win.choose("timeZone", setup.timeZoneFor(code));
            page.next();
        }
        ListBox {
            id: list
            x: panel.column - 2
            y: panel.contentTop - 1
            width: 464; height: 229
            rowHeight: 20.4
            fontSize: 13
            // The suggested region first, then all of them A to Z (as macOS).
            model: [setup.regions.find(r => r.code === win.choices.region) || setup.regions[0]].concat(setup.regions)
            focusRing: true
            highlight: Theme.selection
            highlightText: "white"

        }
    }
    Keys.onReturnPressed: panel.next()
    focus: true
}
