// SPDX-License-Identifier: GPL-3.0-or-later
// Update Computer Automatically; Continue then sets everything up.
import QtQuick
import ".."

Item {
    id: page
    signal next
    signal back
    anchors.fill: parent

    property string error: ""

    Panel {
        id: panel
        anchors.centerIn: parent
        icon: "update"
        iconSize: 88
        titleGap: 32
        title: qsTr("Update Computer Automatically")
        body: page.error !== "" ? qsTr("Your computer couldn't be set up: %1").arg(page.error)
              : qsTr("Future software updates will be automatically downloaded and installed for you as they're released. You can manage this in Software Update settings.")
        primaryText: page.error !== "" ? qsTr("Try Again") : qsTr("Continue")
        onBack: page.back()
        onNext: {
            page.error = "";
            win.choose("autoUpdate", true);
            panel.busy = true;
            setup.finish(win.choices);
        }
    }
    Connections {
        target: setup
        function onFinished(ok, message) {
            panel.busy = false;
            if (ok) page.next();
            else page.error = message !== "" ? message : qsTr("the helper stopped.");
        }
    }
    Keys.onReturnPressed: if (!panel.busy) panel.next()
    focus: true
}
