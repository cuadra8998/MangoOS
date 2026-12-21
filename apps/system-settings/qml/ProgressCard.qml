// SPDX-License-Identifier: GPL-3.0-or-later
// macOS 26's progress card (Software Update while it prepares): the system's
// icon, what is happening, the bar, "About 5 minutes remaining" below it,
// and a stop button at the end. The time left is worked out from the
// progress so far.
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami

Item {
    id: card
    property string title
    property real value: 0          // 0..1
    property string detail: ""      // shown instead of the time left, if set
    property bool cancellable: false
    signal cancelRequested()

    readonly property bool dark: Kirigami.ColorUtils.brightnessForColor(Kirigami.Theme.backgroundColor) === Kirigami.ColorUtils.Dark
    Layout.fillWidth: true
    implicitHeight: 68

    // Time left from the pace so far (once there is enough to go on).
    property double startedAt: 0
    property double now: 0
    onVisibleChanged: if (visible) { startedAt = Date.now(); now = startedAt; }
    Component.onCompleted: { startedAt = Date.now(); now = startedAt; }
    Timer { interval: 1000; repeat: true; running: card.visible; onTriggered: card.now = Date.now() }
    readonly property string remaining: {
        if (value <= 0.03 || now - startedAt < 4000) return i18n("Calculating time remaining…");
        if (value >= 0.995) return i18n("Almost done…");
        const seconds = (now - startedAt) / 1000 * (1 - value) / value;
        if (seconds < 60) return i18n("Less than a minute remaining");
        const minutes = Math.round(seconds / 60);
        return minutes === 1 ? i18n("About a minute remaining") : i18n("About %1 minutes remaining", minutes);
    }

    RowLayout {
        anchors.fill: parent
        anchors.leftMargin: 10
        anchors.rightMargin: 12
        spacing: 9
        Rectangle {
            implicitWidth: 28; implicitHeight: 28
            radius: 14
            clip: true
            color: "transparent"
            Image {
                anchors.fill: parent
                source: Qt.resolvedUrl("../images/mangoos-logo.svg")
                sourceSize: Qt.size(56, 56)
                fillMode: Image.PreserveAspectFit
            }
        }
        ColumnLayout {
            Layout.fillWidth: true
            spacing: 4
            QQC2.Label {
                Layout.fillWidth: true
                text: card.title
                elide: Text.ElideRight
            }
            MacProgressBar {
                Layout.fillWidth: true
                value: card.value
            }
            QQC2.Label {
                Layout.fillWidth: true
                text: card.detail !== "" ? card.detail : card.remaining
                opacity: 0.6
                font.pointSize: Kirigami.Theme.smallFont.pointSize
                elide: Text.ElideRight
            }
        }
        // Stop: a grey disc with a cross.
        QQC2.AbstractButton {
            visible: card.cancellable
            Layout.alignment: Qt.AlignVCenter
            implicitWidth: 15; implicitHeight: 15
            onClicked: card.cancelRequested()
            background: Rectangle {
                radius: width / 2
                color: card.dark ? Qt.rgba(1, 1, 1, parent.down ? 0.75 : 0.55) : Qt.rgba(0, 0, 0, parent.down ? 0.45 : 0.3)
            }
            contentItem: Item {
                Rectangle { anchors.centerIn: parent; width: 7; height: 1.5; radius: 0.75; rotation: 45; color: card.dark ? "#1e1e1e" : "white" }
                Rectangle { anchors.centerIn: parent; width: 7; height: 1.5; radius: 0.75; rotation: -45; color: card.dark ? "#1e1e1e" : "white" }
            }
        }
    }
}
