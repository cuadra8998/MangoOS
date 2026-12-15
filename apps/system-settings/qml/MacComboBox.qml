// SPDX-License-Identifier: GPL-3.0-or-later
// macOS 26's pop-up button in System Settings: no box, just the value and,
// after it, a grey 17.5-point circle with the up/down chevrons.
import QtQuick
import QtQuick.Controls as QQC2
import org.kde.kirigami as Kirigami

QQC2.ComboBox {
    id: box
    readonly property bool dark: Kirigami.ColorUtils.brightnessForColor(Kirigami.Theme.backgroundColor) === Kirigami.ColorUtils.Dark
    leftPadding: 6
    rightPadding: 17.5 + 6
    topPadding: 0; bottomPadding: 0
    implicitHeight: 22
    implicitWidth: contentItem.implicitWidth + leftPadding + rightPadding
    hoverEnabled: true
    background: Rectangle {
        radius: height / 2
        color: Kirigami.Theme.textColor
        opacity: box.pressed ? 0.10 : box.hovered ? 0.05 : 0
    }
    // (a read-only TextInput: KDE's ComboBox asks its content for text positions)
    contentItem: TextInput {
        text: box.displayText
        readOnly: true
        activeFocusOnPress: false
        selectByMouse: false
        horizontalAlignment: Text.AlignRight
        verticalAlignment: Text.AlignVCenter
        clip: true
        font: box.font
        color: Kirigami.Theme.textColor
        opacity: box.enabled ? 1 : 0.45
    }
    indicator: Rectangle {
        x: box.width - width - 0.25
        anchors.verticalCenter: parent.verticalCenter
        width: 17.5; height: 17.5; radius: width / 2
        color: box.dark ? Qt.rgba(1, 1, 1, 0.14) : Qt.rgba(0, 0, 0, 0.078)
        opacity: box.enabled ? 1 : 0.45
        Canvas {
            anchors.fill: parent
            property color ink: Kirigami.Theme.textColor
            onInkChanged: requestPaint()
            onPaint: {
                const c = getContext("2d");
                c.reset();
                c.strokeStyle = ink; c.lineWidth = 1.4; c.lineCap = "round"; c.lineJoin = "round";
                const m = width / 2;
                c.beginPath();
                c.moveTo(m - 3, m - 1.6); c.lineTo(m, m - 4.4); c.lineTo(m + 3, m - 1.6);
                c.moveTo(m - 3, m + 1.6); c.lineTo(m, m + 4.4); c.lineTo(m + 3, m + 1.6);
                c.stroke();
            }
        }
    }
}
