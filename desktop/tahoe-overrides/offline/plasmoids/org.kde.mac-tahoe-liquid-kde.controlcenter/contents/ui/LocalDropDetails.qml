// SPDX-License-Identifier: GPL-3.0-or-later
// MangoOS: Control Center's LocalDrop module (AirDrop on LocalSend), laid
// out as macOS's AirDrop module: the switch, who can discover this computer,
// and a way into LocalDrop in Pantry. Built from Tahoe's Control Center parts
// (https://github.com/lestercorderomurillo/macos-tahoe-liquid-kde).
import QtQuick
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
ColumnLayout {
    id: view
    // Set by ControlView: the mode Pantry reports ("off", "minutes 7", "everyone").
    property string status: "everyone"
    signal modeRequested(string mode)
    signal openRequested()
    spacing: 2
    Layout.preferredWidth: 280
    readonly property bool on: status !== "off" && status !== ""
    readonly property int minutesLeft: /^minutes (\d+)/.test(status) ? Number(/^minutes (\d+)/.exec(status)[1]) : 0
    MacSwitchHeader {
        text: i18n("LocalDrop")
        checked: view.on
        onClicked: view.modeRequested(view.on ? "off" : "everyone")
    }
    ControlLabel {
        Layout.fillWidth: true
        Layout.leftMargin: 6; Layout.rightMargin: 6; Layout.bottomMargin: 4
        text: i18n("LocalDrop lets you share instantly with people nearby who have LocalSend.")
        wrapMode: Text.Wrap
        font.pixelSize: 11
        opacity: 0.65
    }
    component Choice: StatusMenuRow {
        id: choice
        property bool ticked: false
        Layout.fillWidth: true
        leftPadding: 26
        ControlLabel {
            visible: choice.ticked
            x: 9
            anchors.verticalCenter: parent.verticalCenter
            text: "✓"
            font.pixelSize: 13
        }
    }
    Choice {
        text: i18n("No One")
        ticked: !view.on
        onClicked: view.modeRequested("off")
    }
    Choice {
        text: i18n("Everyone for 10 Minutes")
        ticked: view.minutesLeft > 0
        detail: view.minutesLeft > 0 ? i18np("%1 min left", "%1 min left", view.minutesLeft) : ""
        onClicked: view.modeRequested("minutes")
    }
    Choice {
        text: i18n("Everyone")
        ticked: view.status === "everyone"
        onClicked: view.modeRequested("everyone")
    }
    StatusMenuDivider {}
    StatusMenuRow {
        Layout.fillWidth: true
        text: i18n("LocalDrop Settings…")
        onClicked: view.openRequested()
    }
}
