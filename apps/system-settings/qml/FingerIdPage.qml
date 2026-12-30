// SPDX-License-Identifier: GPL-3.0-or-later
// FingerID & Password: MangoOS's Touch ID & Password. As on macOS 26: the
// saved fingerprints as tiles with "Add Fingerprint" beside them, what
// FingerID is used for, and the login password. Adding a fingerprint opens
// macOS's sheet: the fingerprint fills in, scan by scan, as you lift and
// rest your finger; halfway it asks you to adjust your grip for the edges.
// Fingerprints are kept by the system's fingerprint service (fprintd, see
// src/fingerid.cpp); the switches are read by the login rules
// (mangoos-fingerid-check).
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami

SettingsPage {
    id: page
    // Without a fingerprint reader it's macOS's "Login Password": the
    // password alone, nothing about FingerID (2026-12-30).
    title: readerFound ? i18n("FingerID & Password") : i18n("Login Password")

    readonly property color fingerColor: "#e5335f"
    readonly property int maxFingers: 3

    function fingerName(f) {
        const names = {
            "right-index-finger": i18n("Right Index"), "left-index-finger": i18n("Left Index"),
            "right-thumb": i18n("Right Thumb"), "left-thumb": i18n("Left Thumb"),
            "right-middle-finger": i18n("Right Middle"), "left-middle-finger": i18n("Left Middle"),
            "right-ring-finger": i18n("Right Ring"), "left-ring-finger": i18n("Left Ring"),
            "right-little-finger": i18n("Right Little"), "left-little-finger": i18n("Left Little"),
        };
        return names[f] || f;
    }

    // ---- What FingerID is used for (on unless turned off) ----
    property bool forUnlock: host.readConfig("mangoosrc", "FingerID", "Unlock", "true") !== "false"
    property bool forAdmin: host.readConfig("mangoosrc", "FingerID", "Admin", "true") !== "false"
    function setUse(key, on) {
        host.writeConfig("mangoosrc", "FingerID", key, on ? "true" : "false");
        if (key === "Admin") {
            // The password popup's login rules can only see this marker
            // (mangoos-fingerid-env.sh makes it again at every login).
            host.runAsync("sh", ["-c", on ? 'rm -f "$XDG_RUNTIME_DIR/mangoos-fingerid-admin-off"'
                                          : ': > "$XDG_RUNTIME_DIR/mangoos-fingerid-admin-off"'], () => {});
        }
    }

    Component.onCompleted: { fingerId.refresh(); markReady(); }
    onVisibleChanged: if (visible) fingerId.refresh()

    // The marker the lock screen and login rules go by: FingerID can be used
    // (a reader, and a finger saved). Made at login too (mangoos-fingerid-env.sh).
    readonly property bool fingerReady: readerFound && fingerId.fingers.length > 0
    onFingerReadyChanged: markReady()
    function markReady() {
        host.runAsync("sh", ["-c", fingerReady
            ? `printf '<svg xmlns="http://www.w3.org/2000/svg" width="1" height="1"/>\\n' > "$XDG_RUNTIME_DIR/mangoos-fingerid-ready.svg"`
            : 'rm -f "$XDG_RUNTIME_DIR/mangoos-fingerid-ready.svg"'], () => {});
    }

    // ---- Fingerprints ----------------------------------------------------------------------
    SettingsGroup {
        visible: page.readerFound
        Item {
            Layout.fillWidth: true
            implicitHeight: page.readerFound ? tiles.implicitHeight + 30 : noReader.implicitHeight + 28

            // No reader (or no driver for it).
            ColumnLayout {
                id: noReader
                visible: !page.readerFound
                anchors.left: parent.left; anchors.right: parent.right
                anchors.margins: 14
                anchors.verticalCenter: parent.verticalCenter
                spacing: 4
                QQC2.Label {
                    Layout.fillWidth: true
                    text: i18n("No fingerprint reader found")
                    font.weight: Font.DemiBold
                }
                QQC2.Label {
                    Layout.fillWidth: true
                    wrapMode: Text.Wrap
                    opacity: 0.6
                    text: i18n("FingerID needs a fingerprint reader the system has a driver for. If your computer has one built in, it may become available after the next MangoOS update.")
                }
            }

            Row {
                id: tiles
                visible: page.readerFound
                anchors.left: parent.left
                anchors.leftMargin: 14
                anchors.verticalCenter: parent.verticalCenter
                spacing: 18

                Repeater {
                    model: fingerId.fingers
                    delegate: Column {
                        id: tile
                        required property string modelData
                        spacing: 6
                        Item {
                            width: 76; height: 76
                            HoverHandler { id: tileHover }
                            Rectangle {
                                anchors.fill: parent
                                radius: 14
                                color: page.dark ? Qt.rgba(1, 1, 1, 0.08) : Qt.rgba(0, 0, 0, 0.04)
                                border.width: 1
                                border.color: page.dark ? Qt.rgba(1, 1, 1, 0.08) : Qt.rgba(0, 0, 0, 0.08)
                            }
                            Kirigami.Icon {
                                anchors.centerIn: parent
                                width: 50; height: 50
                                source: Qt.resolvedUrl("../images/fingerprint.svg")
                                isMask: true
                                color: page.fingerColor
                            }
                            // Delete: a grey disc with a cross, on hover (macOS).
                            QQC2.AbstractButton {
                                visible: tileHover.hovered
                                x: -6; y: -6
                                width: 20; height: 20
                                onClicked: { removeDialog.finger = tile.modelData; removeDialog.open(); }
                                background: Rectangle { radius: 10; color: page.dark ? "#8e8e93" : "#6e6e73" }
                                contentItem: Item {
                                    Rectangle { anchors.centerIn: parent; width: 9; height: 1.8; radius: 0.9; rotation: 45; color: "white" }
                                    Rectangle { anchors.centerIn: parent; width: 9; height: 1.8; radius: 0.9; rotation: -45; color: "white" }
                                }
                            }
                        }
                        QQC2.Label {
                            width: 76
                            horizontalAlignment: Text.AlignHCenter
                            text: page.fingerName(tile.modelData)
                            font.pointSize: Kirigami.Theme.smallFont.pointSize
                            elide: Text.ElideRight
                        }
                    }
                }

                // Add Fingerprint: a dashed circle with a plus.
                Column {
                    visible: fingerId.fingers.length < page.maxFingers
                    spacing: 6
                    QQC2.AbstractButton {
                        width: 76; height: 76
                        onClicked: enrollSheet.start()
                        background: Item {}
                        contentItem: Item {
                            Canvas {
                                id: dashed
                                anchors.centerIn: parent
                                width: 58; height: 58
                                property color ink: Kirigami.Theme.textColor
                                onInkChanged: requestPaint()
                                onPaint: {
                                    const ctx = getContext("2d");
                                    ctx.reset();
                                    ctx.strokeStyle = Qt.rgba(ink.r, ink.g, ink.b, 0.35);
                                    ctx.lineWidth = 1.5;
                                    ctx.setLineDash([4, 3]);
                                    ctx.beginPath();
                                    ctx.arc(width / 2, height / 2, width / 2 - 1, 0, 2 * Math.PI);
                                    ctx.stroke();
                                }
                            }
                            Rectangle { anchors.centerIn: parent; width: 20; height: 2; radius: 1; color: Kirigami.Theme.textColor; opacity: 0.55 }
                            Rectangle { anchors.centerIn: parent; width: 2; height: 20; radius: 1; color: Kirigami.Theme.textColor; opacity: 0.55 }
                        }
                    }
                    QQC2.Label {
                        width: 76
                        horizontalAlignment: Text.AlignHCenter
                        text: i18n("Add Fingerprint")
                        font.pointSize: Kirigami.Theme.smallFont.pointSize
                        wrapMode: Text.Wrap
                    }
                }
            }
        }
    }
    readonly property bool readerFound: fingerId.available

    // ---- Use FingerID for -------------------------------------------------------------------
    SettingsGroup {
        title: i18n("Use FingerID for")
        visible: page.readerFound
        SettingsRow {
            label: i18n("Unlocking your computer")
            description: i18n("Unlock from the lock screen and when waking from sleep. Your password is still needed after a restart.")
            MacSwitch {
                checked: page.forUnlock
                onToggled: { page.forUnlock = checked; page.setUse("Unlock", checked); }
            }
        }
        SettingsRow {
            label: i18n("Allowing changes")
            description: i18n("Installing software, changing system settings and other requests for your password.")
            separator: false
            MacSwitch {
                checked: page.forAdmin
                onToggled: { page.forAdmin = checked; page.setUse("Admin", checked); }
            }
        }
    }

    // ---- Password ---------------------------------------------------------------------------
    SettingsGroup {
        title: page.readerFound ? i18n("Password") : ""
        SettingsRow {
            label: i18n("Login password")
            description: page.readerFound ? i18n("Used to log in, unlock and allow changes when FingerID isn't available.")
                                          : i18n("Used to log in, unlock and allow changes.")
            separator: false
            QQC2.Button {
                text: i18n("Change…")
                onClicked: passwordSheet.ask()
            }
        }
    }

    // ---- Remove a fingerprint ---------------------------------------------------------------
    Kirigami.PromptDialog {
        id: removeDialog
        property string finger
        title: i18n("Delete “%1”?", page.fingerName(finger))
        subtitle: i18n("You'll need to add it again to use it with FingerID.")
        standardButtons: Kirigami.Dialog.Cancel
        customFooterActions: [
            Kirigami.Action {
                text: i18n("Delete")
                onTriggered: { fingerId.remove(removeDialog.finger); removeDialog.close(); }
            }
        ]
    }

    // ---- Change the password ----------------------------------------------------------------
    Kirigami.Dialog {
        id: passwordSheet
        property string path
        function ask() {
            const me = host.users().find(u => u.current);
            path = me ? me.path : "";
            newPass.text = ""; verifyPass.text = ""; hintField.text = ""; failed.visible = false;
            open();
            newPass.forceActiveFocus();
        }
        title: i18n("Change Password")
        padding: 20
        preferredWidth: Kirigami.Units.gridUnit * 22
        standardButtons: Kirigami.Dialog.Cancel | Kirigami.Dialog.Ok
        Component.onCompleted: standardButton(Kirigami.Dialog.Ok).enabled = Qt.binding(() => newPass.text.length > 0 && newPass.text === verifyPass.text && passwordSheet.path !== "")
        // Asks for the current password first (the system's rule).
        onAccepted: host.accounts(path, "SetPassword", [host.hashPassword(newPass.text), hintField.text.trim()], (ok, error) => {
            if (!ok && error && !/dismissed|cancel|not authorized/i.test(error)) { failed.text = error; failed.visible = true; open(); }
        })
        ColumnLayout {
            spacing: 10
            QQC2.Label {
                Layout.fillWidth: true
                wrapMode: Text.Wrap
                opacity: 0.7
                text: i18n("You'll be asked for your current password. Use the new one the next time you log in or unlock.")
            }
            Kirigami.FormLayout {
                Layout.fillWidth: true
                QQC2.TextField { id: newPass; Kirigami.FormData.label: i18n("New password:"); echoMode: TextInput.Password }
                QQC2.TextField { id: verifyPass; Kirigami.FormData.label: i18n("Verify:"); echoMode: TextInput.Password }
                QQC2.TextField { id: hintField; Kirigami.FormData.label: i18n("Password hint:"); placeholderText: i18n("Recommended") }
            }
            QQC2.Label {
                id: failed
                visible: false
                Layout.fillWidth: true
                wrapMode: Text.Wrap
                color: Kirigami.Theme.negativeTextColor
            }
        }
    }

    // ---- Add a fingerprint: macOS's sheet ---------------------------------------------------
    QQC2.Popup {
        id: enrollSheet
        parent: QQC2.Overlay.overlay
        anchors.centerIn: parent
        modal: true
        closePolicy: QQC2.Popup.NoAutoClose
        width: 380
        padding: 24

        // 0..1 of the scans; phase: wait (the password), place, lift, grip, done, failed
        property real progress: 0
        property string phase: "wait"
        property string hint: ""
        property string finger: ""

        function start() {
            progress = 0; hint = ""; phase = "wait";
            finger = fingerId.nextFinger();
            open();
            fingerId.enroll(finger);
        }
        Connections {
            target: fingerId
            function onStarted() {
                if (enrollSheet.phase === "wait") enrollSheet.phase = "place";
            }
            function onScanned(done, stages) {
                enrollSheet.hint = "";
                enrollSheet.progress = stages > 0 ? done / stages : 0;
                if (enrollSheet.progress >= 1) return;
                enrollSheet.phase = enrollSheet.progress >= 0.6 ? "grip" : "lift";
            }
            function onRetry(message) { enrollSheet.hint = message; }
            function onFinished(ok, message) {
                if (!enrollSheet.opened) return;
                if (ok) { enrollSheet.progress = 1; enrollSheet.phase = "done"; return; }
                // Cancelled at the password prompt: just close.
                if (message === "") { enrollSheet.close(); return; }
                enrollSheet.phase = "failed";
                enrollSheet.hint = message;
            }
        }

        background: Rectangle {
            radius: 16
            color: page.dark ? "#2c2c2e" : "#f2f2f7"
            border.width: 1
            border.color: page.dark ? Qt.rgba(1, 1, 1, 0.12) : Qt.rgba(0, 0, 0, 0.12)
        }

        contentItem: ColumnLayout {
            spacing: 0
            // The fingerprint fills in from the bottom, scan by scan.
            Item {
                Layout.alignment: Qt.AlignHCenter
                Layout.topMargin: 6
                implicitWidth: 120; implicitHeight: 120
                Kirigami.Icon {
                    anchors.fill: parent
                    source: Qt.resolvedUrl("../images/fingerprint.svg")
                    isMask: true
                    color: page.dark ? Qt.rgba(1, 1, 1, 0.22) : Qt.rgba(0, 0, 0, 0.16)
                }
                Item {
                    anchors.bottom: parent.bottom
                    width: parent.width
                    height: parent.height * enrollSheet.progress
                    clip: true
                    Behavior on height { NumberAnimation { duration: 350; easing.type: Easing.OutCubic } }
                    Kirigami.Icon {
                        anchors.bottom: parent.bottom
                        width: 120; height: 120
                        source: Qt.resolvedUrl("../images/fingerprint.svg")
                        isMask: true
                        color: page.fingerColor
                    }
                }
                // Done: a check over it.
                Rectangle {
                    visible: enrollSheet.phase === "done"
                    anchors.right: parent.right; anchors.bottom: parent.bottom
                    width: 34; height: 34; radius: 17
                    color: "#34c759"
                    Kirigami.Icon { anchors.centerIn: parent; width: 20; height: 20; source: "checkmark-symbolic"; isMask: true; color: "white" }
                }
            }
            QQC2.Label {
                Layout.fillWidth: true
                Layout.topMargin: 18
                horizontalAlignment: Text.AlignHCenter
                font.weight: Font.Bold
                font.pointSize: Kirigami.Theme.defaultFont.pointSize * 1.25
                text: ({
                    wait: i18n("Add a Fingerprint"),
                    place: i18n("Place Your Finger"),
                    lift: i18n("Lift and Rest Your Finger"),
                    grip: i18n("Adjust Your Grip"),
                    done: i18n("FingerID Is Ready"),
                    failed: i18n("Fingerprint Not Added"),
                })[enrollSheet.phase]
            }
            QQC2.Label {
                Layout.fillWidth: true
                Layout.topMargin: 6
                horizontalAlignment: Text.AlignHCenter
                wrapMode: Text.Wrap
                opacity: 0.7
                text: enrollSheet.hint !== "" ? enrollSheet.hint : ({
                    wait: i18n("Enter your password to continue."),
                    place: i18n("Rest your finger on the fingerprint reader."),
                    lift: i18n("Lift and rest your finger on the reader, again and again."),
                    grip: i18n("Now rest the edges of your fingertip on the reader."),
                    done: i18n("You can use your %1 to unlock your computer and allow changes.", page.fingerName(enrollSheet.finger).toLowerCase()),
                    failed: "",
                })[enrollSheet.phase]
            }
            RowLayout {
                Layout.topMargin: 22
                Layout.alignment: Qt.AlignRight
                spacing: 8
                QQC2.Button {
                    visible: enrollSheet.phase !== "done"
                    text: enrollSheet.phase === "failed" ? i18n("Try Again") : i18n("Cancel")
                    onClicked: {
                        if (enrollSheet.phase === "failed") { enrollSheet.start(); return; }
                        fingerId.cancel();
                        enrollSheet.close();
                    }
                }
                QQC2.Button {
                    visible: enrollSheet.phase === "done" || enrollSheet.phase === "failed"
                    text: i18n("Done")
                    highlighted: true
                    onClicked: enrollSheet.close()
                }
            }
        }
    }
}
