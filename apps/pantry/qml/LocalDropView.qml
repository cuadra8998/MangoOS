// SPDX-License-Identifier: GPL-3.0-or-later
// LocalDrop: MangoOS's AirDrop, laid out as macOS's AirDrop window. Rings
// around the LocalDrop mark, nearby devices on them. Drop files on a device
// (or click it) to send; right-click for text, folders and favourites. A
// request coming in pops up over the sender's bubble: Decline or Accept.
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Dialogs
import QtQuick.Shapes as Shapes
import org.kde.kirigami as Kirigami

Item {
    id: view
    clip: true
    // Items chosen with Send with LocalDrop, waiting for people to tap.
    property var staged: []
    signal unstage()

    readonly property real centerX: width / 2
    // The AirDrop status line takes a line of its own: everything above it moves up.
    readonly property real centerY: height - 140 - (airdropLine.visible ? 24 : 0)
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
    function bubbleFor(id) {
        for (let i = 0; i < bubbles.count; ++i) {
            const b = bubbles.itemAt(i);
            if (b && b.modelData.id === id) return b;
        }
        return null;
    }
    function humanSize(bytes) {
        if (bytes < 1024) return qsTr("%1 bytes").arg(bytes);
        if (bytes < 1048576) return qsTr("%1 KB").arg(Math.round(bytes / 1024));
        if (bytes < 1073741824) return qsTr("%1 MB").arg((bytes / 1048576).toFixed(1));
        return qsTr("%1 GB").arg((bytes / 1073741824).toFixed(2));
    }

    Component.onCompleted: localDrop.setWatching(visible)
    onVisibleChanged: localDrop.setWatching(visible)
    Component.onDestruction: localDrop.setWatching(false)

    // A popup with a small arrow, above a bubble (or a spot), as macOS draws them.
    component Popover: Rectangle {
        id: pop
        property Item anchor: null
        property real anchorX: view.centerX
        property real anchorY: view.height / 2
        readonly property real tipX: anchor ? anchor.x + anchor.width / 2 : anchorX
        readonly property real tipY: anchor ? anchor.y + 6 : anchorY
        x: Math.max(10, Math.min(view.width - width - 10, tipX - width / 2))
        y: Math.max(10, tipY - height - 10)
        z: 10
        width: 300
        height: content.implicitHeight + 28
        radius: 14
        color: Ink.raised
        border.width: 1
        border.color: Ink.wash(0.12)
        default property alias items: content.data
        Rectangle {
            width: 14; height: 14
            rotation: 45
            color: pop.color
            border.width: 1
            border.color: pop.border.color
            x: Math.max(14, Math.min(pop.width - 28, pop.tipX - pop.x - 7))
            y: pop.height - 8
            z: -1
        }
        Rectangle {  // hides the arrow's top border inside the card
            x: 1; y: pop.height - 16; width: pop.width - 2; height: 15; radius: 13
            color: pop.color
        }
        Column {
            id: content
            x: 16; y: 14
            width: pop.width - 32
            spacing: 10
        }
        // Clicks inside stay inside.
        TapHandler {}
    }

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
        text: localDrop.engine === "busy" ? qsTr("Another app is using LocalDrop's connection.")
            : qsTr("LocalDrop lets you share instantly with people nearby.")
        color: Ink.text
        font.pixelSize: 13
    }
    Text {
        id: discover
        visible: localDrop.engine === "ready" || localDrop.engine === "multidrop"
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
    // AirDrop for iPhones (MultiDrop and Owly): on, or what's in the way. Owly's
    // own explanation (airdrop.say) is technical, so it isn't shown here.
    Text {
        id: airdropLine
        readonly property var a: localDrop.airdrop
        visible: localDrop.engine === "multidrop" && text !== ""
        anchors.horizontalCenter: mark.horizontalCenter
        y: discover.y + 24
        width: Math.min(view.width - 40, 380)
        horizontalAlignment: Text.AlignHCenter
        wrapMode: Text.Wrap
        text: !a || a.state === undefined ? ""
            : a.state === "on" ? qsTr("iPhones, iPads and Macs nearby can see this computer.")
            : a.state === "starting" ? qsTr("Turning on AirDrop…")
            : a.error ? qsTr("AirDrop couldn't turn on: %1").arg(a.error)
            : localDrop.mode === "off" ? ""
            : !a.installed ? qsTr("AirDrop for iPhones isn't installed.")
            : !a.ready ? qsTr("iPhones can't see this computer: its Wi-Fi card can't do AirDrop.")
            : ""
        color: Ink.wash(0.55)
        font.pixelSize: 11
    }
    QQC2.Button {
        visible: localDrop.engine === "busy"
        anchors.horizontalCenter: mark.horizontalCenter
        y: blurb.y + 24
        text: qsTr("Use LocalDrop")
        onClicked: localDrop.takeOver()
    }
    PantryMenu {
        id: discoverMenu
        PantryMenuItem { text: view.modeNames.off; checked: localDrop.mode === "off"; onTriggered: localDrop.setMode("off") }
        PantryMenuItem { text: view.modeNames.minutes; checked: localDrop.mode === "minutes"; onTriggered: localDrop.setMode("minutes") }
        PantryMenuItem { text: view.modeNames.everyone; checked: localDrop.mode === "everyone"; onTriggered: localDrop.setMode("everyone") }
    }

    // ---- What's being shared, from Send with LocalDrop ----------------------------------------
    Row {
        visible: view.staged.length > 0
        anchors.horizontalCenter: parent.horizontalCenter
        y: 18
        spacing: 12
        Text {
            text: view.staged.length === 1
                ? qsTr("Choose who to send “%1” to").arg(decodeURIComponent(String(view.staged[0]).split("/").pop()))
                : qsTr("Choose who to send %n items to", "", view.staged.length)
            color: Ink.text
            font.pixelSize: 13
            font.weight: Font.DemiBold
        }
        Text {
            text: qsTr("Share via Link")
            color: Ink.accent
            font.pixelSize: 13
            HoverHandler { cursorShape: Qt.PointingHandCursor }
            TapHandler { onTapped: localDrop.startShare(view.staged) }
        }
        Text {
            text: qsTr("Done")
            color: Ink.accent
            font.pixelSize: 13
            font.weight: Font.DemiBold
            HoverHandler { cursorShape: Qt.PointingHandCursor }
            TapHandler { onTapped: view.unstage() }
        }
    }

    // ---- No one yet ----------------------------------------------------------------------------
    Text {
        visible: localDrop.devices.length === 0
        anchors.horizontalCenter: parent.horizontalCenter
        y: Math.max(48, view.centerY - 2.5 * view.ringStep)
        width: Math.min(parent.width - 40, 360)
        horizontalAlignment: Text.AlignHCenter
        wrapMode: Text.Wrap
        text: localDrop.scanning ? qsTr("Looking for people nearby…")
            : localDrop.engine === "multidrop"
              ? qsTr("No one nearby. iPhones need AirDrop on, Android phones Quick Share, on the same network.")
              : qsTr("No one nearby. They need LocalDrop, or LocalSend on a phone or computer, on the same network.")
        color: Ink.wash(0.5)
        font.pixelSize: 12
    }

    // ---- Nearby devices, on the rings ------------------------------------------------------------
    Repeater {
        id: bubbles
        model: localDrop.devices
        delegate: Item {
            id: device
            required property var modelData
            required property int index
            readonly property var spot: view.spot(index, view.deviceCount)
            readonly property real angle: spot.angle
            readonly property real r: spot.ring * view.ringStep + 6
            readonly property bool busy: modelData.state === "waiting" || modelData.state === "sending"
            readonly property bool receiving: modelData.state === "receiving"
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
                // A favourite wears a small star.
                Rectangle {
                    visible: device.modelData.favorite
                    x: parent.width - 20; y: -2
                    width: 22; height: 22; radius: 11
                    color: Ink.raised
                    border.width: 1; border.color: Ink.wash(0.12)
                    Text { anchors.centerIn: parent; text: "★"; color: "#ff9f0a"; font.pixelSize: 12 }
                }
                // Progress around the picture, sending or receiving, as AirDrop's.
                Shapes.Shape {
                    visible: device.busy || device.receiving || device.modelData.state === "sent" || device.modelData.state === "received"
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
                    acceptedButtons: Qt.LeftButton
                    onTapped: {
                        if (device.busy) localDrop.cancel(device.modelData.id);
                        else if (device.modelData.state === "pin") pinPop.open(device);
                        else if (view.staged.length) localDrop.send(device.modelData.id, view.staged);
                        else { picker.deviceId = device.modelData.id; picker.open(); }
                    }
                }
                TapHandler {
                    acceptedButtons: Qt.RightButton
                    onTapped: { deviceMenu.device = device.modelData; deviceMenu.popup(); }
                }
                DropArea {
                    id: drop
                    anchors.fill: parent
                    anchors.margins: -10
                    keys: ["text/uri-list", "text/plain"]
                    onDropped: drop => {
                        if (drop.hasUrls) localDrop.send(device.modelData.id, drop.urls);
                        else if (drop.hasText) localDrop.sendText(device.modelData.id, drop.text);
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
                color: device.modelData.state === "sent" || device.modelData.state === "received" ? Ink.accent
                     : device.modelData.state === "declined" || device.modelData.state === "failed" || device.modelData.state === "pin" ? "#ff453a"
                     : Ink.wash(0.5)
                font.pixelSize: 11
            }
        }
    }

    PantryMenu {
        id: deviceMenu
        property var device: ({})
        PantryMenuItem { text: qsTr("Send Files…"); onTriggered: { picker.deviceId = deviceMenu.device.id; picker.open(); } }
        PantryMenuItem { text: qsTr("Send Folder…"); onTriggered: { folderPicker.deviceId = deviceMenu.device.id; folderPicker.open(); } }
        PantryMenuItem { text: qsTr("Send Text…"); onTriggered: textPop.open(view.bubbleFor(deviceMenu.device.id)) }
        PantryMenuItem { text: qsTr("Send Clipboard"); onTriggered: { clip.text = ""; clip.paste(); localDrop.sendText(deviceMenu.device.id, clip.text); } }
        PantrySeparator {}
        PantryMenuItem {
            text: deviceMenu.device.favorite ? qsTr("Remove from Favorites") : qsTr("Add to Favorites")
            onTriggered: localDrop.toggleFavorite(deviceMenu.device.id)
        }
    }
    // Reads the clipboard's text.
    TextEdit { id: clip; visible: false }

    // ---- A request coming in: over the sender's bubble -------------------------------------------
    Popover {
        id: incomingPop
        readonly property var req: localDrop.incoming
        readonly property string phase: req.state || ""
        visible: phase !== ""
        anchor: visible ? view.bubbleFor(req.deviceId) : null
        anchorY: 120
        Text {
            width: parent.width
            wrapMode: Text.Wrap
            color: Ink.text
            font.pixelSize: 13
            text: {
                const r = incomingPop.req, who = "<b>" + (r.alias || "") + "</b>";
                if (incomingPop.phase === "asking")
                    return r.isText ? qsTr("%1 sent you a message:").arg(who)
                         : r.count === 1 ? qsTr("%1 would like to share “%2” (%3).").arg(who).arg(r.names[0]).arg(view.humanSize(r.size))
                         : qsTr("%1 would like to share %2 items (%3).").arg(who).arg(r.count).arg(view.humanSize(r.size));
                if (incomingPop.phase === "receiving") return qsTr("Receiving from %1…").arg(who);
                if (incomingPop.phase === "done") return r.isText ? qsTr("Message from %1").arg(who)
                         : r.count === 1 ? qsTr("Received “%1”.").arg(r.names[0]) : qsTr("Received %1 items.").arg(r.count);
                if (incomingPop.phase === "cancelled") return qsTr("%1 stopped sharing.").arg(who);
                return qsTr("Couldn't receive from %1.").arg(who);
            }
        }
        // The message itself
        Rectangle {
            visible: !!incomingPop.req.isText && incomingPop.phase === "asking"
            width: parent.width
            height: Math.min(160, msg.implicitHeight + 16)
            radius: 8
            color: Ink.wash(0.05)
            Flickable {
                anchors.fill: parent; anchors.margins: 8
                contentHeight: msg.implicitHeight
                clip: true
                TextEdit {
                    id: msg
                    width: parent.width
                    readOnly: true; selectByMouse: true
                    wrapMode: Text.Wrap
                    text: incomingPop.req.text || ""
                    color: Ink.text
                    font.pixelSize: 13
                }
            }
        }
        // What's in it (a few names)
        Text {
            visible: incomingPop.phase === "asking" && !incomingPop.req.isText && incomingPop.req.count > 1
            width: parent.width
            elide: Text.ElideRight
            maximumLineCount: 3
            wrapMode: Text.Wrap
            color: Ink.wash(0.55)
            font.pixelSize: 11
            text: (incomingPop.req.names || []).slice(0, 4).join(", ") + ((incomingPop.req.count || 0) > 4 ? "…" : "")
        }
        QQC2.ProgressBar {
            visible: incomingPop.phase === "receiving"
            width: parent.width
            value: incomingPop.req.progress || 0
        }
        Row {
            anchors.right: parent.right
            spacing: 8
            QQC2.Button {
                visible: incomingPop.phase === "asking"
                text: incomingPop.req.isText ? qsTr("Close") : qsTr("Decline")
                onClicked: incomingPop.req.isText ? localDrop.accept() : localDrop.decline()
            }
            QQC2.Button {
                visible: incomingPop.phase === "asking"
                highlighted: true
                text: incomingPop.req.isText ? qsTr("Copy") : qsTr("Accept")
                onClicked: { if (incomingPop.req.isText) localDrop.copyText(incomingPop.req.text); localDrop.accept(); }
            }
            QQC2.Button {
                visible: incomingPop.phase === "receiving"
                text: qsTr("Cancel")
                onClicked: localDrop.cancelIncoming()
            }
            QQC2.Button {
                visible: incomingPop.phase === "done" && !incomingPop.req.isText
                text: incomingPop.req.count === 1 ? qsTr("Open") : qsTr("Show in Folder")
                highlighted: true
                onClicked: { host.open(incomingPop.req.count === 1 ? incomingPop.req.path : incomingPop.req.folder); localDrop.dismissIncoming(); }
            }
            QQC2.Button {
                visible: incomingPop.phase === "done" || incomingPop.phase === "cancelled" || incomingPop.phase === "failed"
                text: qsTr("OK")
                onClicked: localDrop.dismissIncoming()
            }
        }
    }

    // ---- A PIN for a device that asks for one ----------------------------------------------------
    Popover {
        id: pinPop
        visible: false
        property string deviceId
        function open(d) { anchor = d; deviceId = d.modelData.id; pinField.text = ""; visible = true; pinField.forceActiveFocus(); }
        Text { width: parent.width; wrapMode: Text.Wrap; color: Ink.text; font.pixelSize: 13; text: qsTr("This device asks for a PIN.") }
        QQC2.TextField {
            id: pinField
            width: parent.width
            placeholderText: qsTr("PIN")
            echoMode: TextInput.Password
            onAccepted: sendPin.clicked()
        }
        Row {
            anchors.right: parent.right
            spacing: 8
            QQC2.Button { text: qsTr("Cancel"); onClicked: { pinPop.visible = false; localDrop.cancel(pinPop.deviceId); } }
            QQC2.Button { id: sendPin; text: qsTr("Send"); highlighted: true; onClicked: { localDrop.sendPin(pinPop.deviceId, pinField.text); pinPop.visible = false; } }
        }
    }

    // ---- Send Text… ------------------------------------------------------------------------------
    Popover {
        id: textPop
        visible: false
        property string deviceId
        function open(d) { anchor = d; deviceId = d ? d.modelData.id : ""; textField.text = ""; visible = !!d; textField.forceActiveFocus(); }
        Text { width: parent.width; color: Ink.text; font.pixelSize: 13; text: qsTr("Message to %1").arg(textPop.anchor ? textPop.anchor.modelData.alias : "") }
        QQC2.TextArea {
            id: textField
            width: parent.width
            height: 90
            wrapMode: Text.Wrap
            placeholderText: qsTr("Text, a link…")
        }
        Row {
            anchors.right: parent.right
            spacing: 8
            QQC2.Button { text: qsTr("Cancel"); onClicked: textPop.visible = false }
            QQC2.Button { text: qsTr("Send"); highlighted: true; enabled: textField.text.length > 0
                onClicked: { localDrop.sendText(textPop.deviceId, textField.text); textPop.visible = false; } }
        }
    }

    // ---- Don't see who you're looking for? (add by address) and Share via Link --------------------
    Row {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 12
        spacing: 18
        Text {
            id: helpLink
            text: qsTr("Don't see who you're looking for?")
            color: Ink.accent
            font.pixelSize: 12
            HoverHandler { cursorShape: Qt.PointingHandCursor }
            TapHandler { onTapped: { addPop.visible = !addPop.visible; addField.forceActiveFocus(); } }
        }
        Text {
            id: shareLinkButton
            text: qsTr("Share via Link…")
            color: Ink.accent
            font.pixelSize: 12
            HoverHandler { cursorShape: Qt.PointingHandCursor }
            TapHandler { onTapped: sharePicker.open() }
        }
    }
    Popover {
        id: addPop
        visible: false
        anchorX: view.centerX
        anchorY: view.height - 34
        property string result
        Text {
            width: parent.width; wrapMode: Text.Wrap; color: Ink.text; font.pixelSize: 12
            text: qsTr("The other device needs LocalDrop, or the LocalSend app, open and on the same network. If it still doesn't show, add it by its address (shown in LocalSend's settings).")
        }
        QQC2.TextField {
            id: addField
            width: parent.width
            placeholderText: qsTr("192.168.1.20")
            onAccepted: addButton.clicked()
        }
        Text { visible: addPop.result !== ""; width: parent.width; wrapMode: Text.Wrap; color: Ink.wash(0.6); font.pixelSize: 11; text: addPop.result }
        Row {
            anchors.right: parent.right
            spacing: 8
            QQC2.Button { text: qsTr("Close"); onClicked: { addPop.visible = false; addPop.result = ""; } }
            QQC2.Button { id: addButton; text: qsTr("Add"); highlighted: true; enabled: addField.text.length > 0
                onClicked: { addPop.result = qsTr("Looking…"); localDrop.addDevice(addField.text); } }
        }
        Connections {
            target: localDrop
            function onAddDeviceResult(ok, message) {
                addPop.result = ok ? qsTr("Added %1 to your favorites.").arg(message) : message;
                if (ok) addField.text = "";
            }
        }
    }
    Popover {
        id: sharePop
        visible: localDrop.shareLink !== ""
        anchorX: view.centerX
        anchorY: view.height - 34
        Text {
            width: parent.width; wrapMode: Text.Wrap; color: Ink.text; font.pixelSize: 13
            text: qsTr("Anyone on this network with the link can download %n item(s) in a browser, until you stop sharing.", "", localDrop.shareItems.length)
        }
        QQC2.TextField {
            width: parent.width
            readOnly: true
            text: localDrop.shareLink
            onActiveFocusChanged: if (activeFocus) selectAll()
        }
        Row {
            anchors.right: parent.right
            spacing: 8
            QQC2.Button { text: qsTr("Stop Sharing"); onClicked: localDrop.stopShare() }
            QQC2.Button { text: qsTr("Copy Link"); highlighted: true; onClicked: localDrop.copyText(localDrop.shareLink) }
        }
    }

    FileDialog {
        id: picker
        property string deviceId
        title: qsTr("Choose Files to Send")
        fileMode: FileDialog.OpenFiles
        onAccepted: localDrop.send(deviceId, selectedFiles)
    }
    FolderDialog {
        id: folderPicker
        property string deviceId
        title: qsTr("Choose a Folder to Send")
        onAccepted: localDrop.send(deviceId, [selectedFolder])
    }
    FileDialog {
        id: sharePicker
        title: qsTr("Choose Files to Share via Link")
        fileMode: FileDialog.OpenFiles
        onAccepted: localDrop.startShare(selectedFiles)
    }
}
