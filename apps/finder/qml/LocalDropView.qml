// SPDX-License-Identifier: GPL-3.0-or-later
// LocalDrop: MangoOS's AirDrop, laid out as macOS's AirDrop window. Rings
// around the LocalDrop mark, nearby LocalSend devices on them; drop files on
// a device (or click it) to send. "Allow me to be discovered by" below.
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Dialogs
import QtQuick.Shapes as Shapes
import org.kde.kirigami as Kirigami

Item {
    id: view
    clip: true
    // Items chosen with Share > LocalDrop, waiting for a device.
    property var staged: []
    signal stagedSent()
    signal unstage()

    readonly property real centerX: width / 2
    readonly property real centerY: height - 125
    readonly property real ringStep: 77
    readonly property int deviceCount: localDrop.devices.length
    // Up to five on the second ring, the rest on the third, spread over the top.
    function spot(i, n) {
        const ring = i < 5 ? 2 : 3;
        const onRing = ring === 2 ? Math.min(n, 5) : n - 5;
        const slot = ring === 2 ? i : i - 5;
        const spread = onRing > 3 ? 0.75 : 0.5;
        return { ring: ring, angle: Math.PI * (onRing <= 1 ? 1.5 : 1.5 + (slot / (onRing - 1) - 0.5) * spread) };
    }
    readonly property var modeNames: ({ off: qsTr("No One"), minutes: qsTr("Everyone for 10 Minutes"), everyone: qsTr("Everyone") })

    Component.onCompleted: localDrop.setWatching(visible)
    onVisibleChanged: localDrop.setWatching(visible)
    Component.onDestruction: localDrop.setWatching(false)

    // ---- The rings --------------------------------------------------------------------------
    Repeater {
        model: Math.ceil(Math.hypot(view.width / 2, view.centerY) / view.ringStep) + 1
        delegate: Rectangle {
            required property int index
            readonly property real r: (index + 1) * view.ringStep
            x: view.centerX - r; y: view.centerY - r
            width: 2 * r; height: 2 * r
            radius: r
            color: "transparent"
            border.width: 1
            border.color: Ink.wash(0.09)
        }
    }

    // ---- The mark, what it does, who can find you ------------------------------------------
    Kirigami.Icon {
        id: mark
        x: view.centerX - width / 2
        y: view.centerY - height / 2
        width: 64; height: 64
        source: "qrc:/qml/icons/localdrop.svg"
        isMask: true
        color: Ink.accent
    }
    Text {
        id: blurb
        anchors.horizontalCenter: mark.horizontalCenter
        y: view.centerY + 54
        text: localDrop.engine === "ready" ? qsTr("LocalDrop lets you share instantly with people nearby.")
            : localDrop.engine === "installing" ? qsTr("Setting up LocalDrop…")
            : qsTr("LocalDrop needs the LocalSend app.")
        color: Ink.text
        font.pixelSize: 13
    }
    Text {
        id: discover
        visible: localDrop.engine === "ready"
        anchors.horizontalCenter: mark.horizontalCenter
        y: blurb.y + 26
        text: qsTr("Allow me to be discovered by: %1").arg(view.modeNames[localDrop.mode] || "")
              + (localDrop.mode === "minutes" && localDrop.minutesLeft > 0 ? "  ·  " + qsTr("%n min left", "", localDrop.minutesLeft) : "")
              + "  ⌄"
        color: Ink.accent
        font.pixelSize: 13
        HoverHandler { cursorShape: Qt.PointingHandCursor }
        TapHandler { onTapped: discoverMenu.popup(discover, 0, discover.height + 4) }
    }
    QQC2.Button {
        visible: localDrop.engine === "missing" || localDrop.engine === "failed"
        anchors.horizontalCenter: mark.horizontalCenter
        y: blurb.y + 24
        text: localDrop.engine === "failed" ? qsTr("Try Again") : qsTr("Install LocalSend")
        onClicked: localDrop.installEngine()
    }
    FinderMenu {
        id: discoverMenu
        FinderMenuItem { text: view.modeNames.off; checked: localDrop.mode === "off"; onTriggered: localDrop.setMode("off") }
        FinderMenuItem { text: view.modeNames.minutes; checked: localDrop.mode === "minutes"; onTriggered: localDrop.setMode("minutes") }
        FinderMenuItem { text: view.modeNames.everyone; checked: localDrop.mode === "everyone"; onTriggered: localDrop.setMode("everyone") }
    }

    // ---- What's being shared, from Share > LocalDrop ------------------------------------------
    Row {
        visible: view.staged.length > 0
        anchors.horizontalCenter: parent.horizontalCenter
        y: 18
        spacing: 10
        Text {
            text: view.staged.length === 1
                ? qsTr("Choose who to send “%1” to").arg(decodeURIComponent(String(view.staged[0]).split("/").pop()))
                : qsTr("Choose who to send %n items to", "", view.staged.length)
            color: Ink.text
            font.pixelSize: 13
            font.weight: Font.DemiBold
        }
        Text {
            text: qsTr("Cancel")
            color: Ink.accent
            font.pixelSize: 13
            TapHandler { onTapped: view.unstage() }
        }
    }

    // ---- No one yet ----------------------------------------------------------------------------
    Text {
        visible: localDrop.engine === "ready" && localDrop.devices.length === 0
        anchors.horizontalCenter: parent.horizontalCenter
        y: Math.max(24, view.centerY - 2.5 * view.ringStep)
        width: Math.min(parent.width - 40, 360)
        horizontalAlignment: Text.AlignHCenter
        wrapMode: Text.Wrap
        text: localDrop.scanning ? qsTr("Looking for people nearby…")
            : qsTr("No one nearby. To share with someone, they need LocalSend open on the same network.")
        color: Ink.wash(0.5)
        font.pixelSize: 12
    }

    // ---- Nearby devices, on the rings ------------------------------------------------------------
    Repeater {
        model: localDrop.devices
        delegate: Item {
            id: device
            required property var modelData
            required property int index
            readonly property var spot: view.spot(index, view.deviceCount)
            readonly property real angle: spot.angle
            readonly property real r: spot.ring * view.ringStep + 6
            readonly property bool busy: modelData.state === "waiting" || modelData.state === "sending"
            width: 120; height: 120
            x: view.centerX + r * Math.cos(angle) - width / 2
            y: view.centerY + r * Math.sin(angle) - 32
            Behavior on x { NumberAnimation { duration: 250; easing.type: Easing.OutCubic } }
            Behavior on y { NumberAnimation { duration: 250; easing.type: Easing.OutCubic } }

            Rectangle {
                id: bubble
                x: (parent.width - width) / 2
                width: 64; height: 64; radius: 32
                scale: drop.containsDrag || hover.hovered ? 1.06 : 1
                Behavior on scale { NumberAnimation { duration: 120 } }
                gradient: Gradient {
                    GradientStop { position: 0; color: Ink.dark ? "#5a5a5e" : "#dcdce1" }
                    GradientStop { position: 1; color: Ink.dark ? "#3a3a3c" : "#b9b9c0" }
                }
                border.width: drop.containsDrag ? 3 : 0
                border.color: Ink.accent
                Kirigami.Icon {
                    anchors.centerIn: parent
                    width: 34; height: 34
                    source: device.modelData.type === "mobile" ? "smartphone-symbolic"
                          : device.modelData.type === "web" ? "internet-web-browser-symbolic"
                          : device.modelData.type === "server" || device.modelData.type === "headless" ? "network-server-symbolic"
                          : /mac|book|laptop/i.test(device.modelData.model) ? "computer-laptop-symbolic"
                          : "computer-symbolic"
                    fallback: "computer"
                    isMask: true
                    color: "white"
                }
                // Progress around the picture while sending, as AirDrop's.
                Shapes.Shape {
                    visible: device.busy || device.modelData.state === "sent"
                    anchors.fill: parent
                    anchors.margins: -4
                    preferredRendererType: Shapes.Shape.CurveRenderer
                    Shapes.ShapePath {
                        strokeColor: Ink.accent
                        strokeWidth: 3
                        fillColor: "transparent"
                        capStyle: Shapes.ShapePath.RoundCap
                        PathAngleArc {
                            centerX: 36; centerY: 36; radiusX: 34.5; radiusY: 34.5
                            startAngle: -90
                            sweepAngle: device.modelData.state === "waiting" ? 40 : 360 * Math.max(0.02, device.modelData.progress)
                        }
                    }
                    RotationAnimator on rotation {
                        running: device.modelData.state === "waiting"
                        from: 0; to: 360; duration: 1200; loops: Animation.Infinite
                    }
                }
                HoverHandler { id: hover; cursorShape: Qt.PointingHandCursor }
                TapHandler {
                    onTapped: {
                        if (device.busy) localDrop.cancel(device.modelData.id);
                        else if (view.staged.length) { localDrop.send(device.modelData.id, view.staged); view.stagedSent(); }
                        else { picker.deviceId = device.modelData.id; picker.open(); }
                    }
                }
                DropArea {
                    id: drop
                    anchors.fill: parent
                    anchors.margins: -10
                    keys: ["text/uri-list"]
                    onDropped: drop => {
                        if (!drop.hasUrls) return;
                        localDrop.send(device.modelData.id, drop.urls);
                        drop.acceptProposedAction();
                    }
                }
            }
            Text {
                id: name
                anchors.horizontalCenter: parent.horizontalCenter
                y: 70
                width: parent.width
                horizontalAlignment: Text.AlignHCenter
                text: device.modelData.alias
                elide: Text.ElideRight
                maximumLineCount: 2
                wrapMode: Text.Wrap
                color: Ink.text
                font.pixelSize: 12
            }
            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                anchors.top: name.bottom
                anchors.topMargin: 1
                text: device.busy ? device.modelData.message + "  " + qsTr("Cancel") : (device.modelData.message || device.modelData.model)
                color: device.modelData.state === "sent" ? Ink.accent
                     : device.modelData.state === "declined" || device.modelData.state === "failed" ? "#ff453a"
                     : Ink.wash(0.5)
                font.pixelSize: 11
            }
        }
    }

    FileDialog {
        id: picker
        property string deviceId
        title: qsTr("Choose Files to Send")
        fileMode: FileDialog.OpenFiles
        onAccepted: localDrop.send(deviceId, selectedFiles)
    }
}
