// SPDX-License-Identifier: GPL-3.0-or-later
// Install MangoOS, as macOS 26's installer in Recovery: one 818 x 642
// window whose content changes: the intro (the badge, "click Continue"),
// the licence (Agree, then a sheet to confirm), the disk (its icon, size
// and space), then progress with the time left. Unlike macOS's, it lays
// out the disk itself, one of three ways (an alert says which first):
// erasing a whole disk for MangoOS's automatic layout, in the free space
// next to Windows or another system, or on a volume made in Disk Utility,
// keeping that layout. It restarts into Setup Assistant when done. Measured from macOS's,
// scaled to MangoOS's points (x 1.0225).
import QtQuick
import QtQuick.Effects
import ".."

Item {
    id: page
    signal back
    signal open(string what)   // a tool (Disk Utility), in the language chosen
    anchors.fill: parent

    // "intro", "licence", "disk", "installing", "done", "failed"
    property string step: "intro"
    property int chosen: -1
    property real fraction: 0
    property int minutesLeft: -1
    property string stage
    property string error
    property int countdown: 10
    function shot(parts) {
        step = parts[0];
        if (step === "disk" || step === "installing" || step === "done") chosen = defaultDisk;
        if (step === "installing") { fraction = 0.04; minutesLeft = 12; }
        if (parts[1] === "calculating") { fraction = 0.5; minutesLeft = -2; }
        if (parts[1] === "agree") agreeSheet.open();
        if (parts[1] === "cancel") cancelAlert.open();
        if (parts[1] === "erase") eraseAlert.open();
        if (parts[1] === "alongside" || parts[1] === "volume") shotTarget = parts[1];
    }

    // Where MangoOS can go, each disk followed by what's on it for MangoOS:
    //  kind "disk":      the whole disk, erased, MangoOS's automatic layout
    //  kind "alongside": its free space, next to Windows (or another system)
    //  kind "volume":    a volume made in Disk Utility, the layout kept
    readonly property var targets: {
        const out = [];
        for (const d of recovery.disks) {
            out.push(Object.assign({ kind: "disk" }, d));
            if (d.free > 0)
                out.push({ kind: "alongside", device: d.device, model: d.model, size: d.free,
                           removable: d.removable, systems: d.systems || [] });
            for (const v of recovery.volumes)
                if (v.disk === d.device) out.push(Object.assign({ kind: "volume", model: d.model }, v));
        }
        return out;
    }
    // --shot Install/disk/alongside or /volume: chosen once the disks are in.
    property string shotTarget
    onTargetsChanged: if (shotTarget !== "" && targets.length) {
        chosen = targets.findIndex(t => t.kind === shotTarget);
        shotTarget = "";
        if (step === "disk") Qt.callLater(confirm);
    }
    readonly property var disk: chosen >= 0 && chosen < targets.length ? targets[chosen] : null
    // The internal disk is chosen to begin with, and is named "MangoOS HD",
    // as macOS's installer offers "Macintosh HD"; other disks by their model.
    readonly property int defaultDisk: {
        const i = targets.findIndex(t => t.kind === "disk" && !t.removable);
        return i >= 0 ? i : (targets.length ? 0 : -1);
    }
    function others(t) { return (t && t.systems && t.systems.length) ? t.systems.join(qsTr(" and ")) : ""; }
    function diskName(t) {
        if (!t) return "";
        if (t.kind === "alongside") return others(t) ? qsTr("Alongside %1").arg(others(t)) : qsTr("Free Space");
        if (t.kind === "volume") return t.label || t.device.replace("/dev/", "");
        const first = defaultDisk >= 0 ? targets[defaultDisk] : null;
        if (!t.removable && first && t.device === first.device) return "MangoOS HD";
        return t.model || t.device.replace("/dev/", "");
    }
    // The name of the drive a target is on, as its disk shows it
    // ("MangoOS HD", or the model of another disk).
    function driveOf(t) {
        if (!t) return "";
        const device = t.kind === "volume" ? t.disk : t.device;
        const d = targets.find(x => x.kind === "disk" && x.device === device);
        return d ? diskName(d) : (t.model || device);
    }
    // Where it goes, for "MangoOS will be installed …": alongside Windows,
    // in the free space, on the volume "…" or on the disk "…".
    function where(t) {
        if (!t) return "";
        if (t.kind === "alongside")
            return others(t) ? qsTr("alongside %1").arg(others(t)) : qsTr("in the free space on “%1”").arg(driveOf(t));
        if (t.kind === "volume") return qsTr("on the volume “%1”").arg(diskName(t));
        return qsTr("on the disk “%1”").arg(diskName(t));
    }
    // The two lines under a target's name.
    function details(t) {
        if (t.kind === "alongside")
            return [qsTr("%1 free").arg(recovery.sizeText(t.size)), others(t) ? qsTr("Keeps %1").arg(others(t)) : t.device];
        if (t.kind === "volume")
            return [qsTr("%1 total").arg(recovery.sizeText(t.size)), qsTr("Your layout · %1").arg(t.device.replace("/dev/", ""))];
        return [qsTr("%1 total").arg(recovery.sizeText(t.size)), t.device];
    }
    // What Install does with the selection: the alert that says so first.
    function confirm() {
        if (!disk) return;
        if (disk.kind === "alongside") alongsideAlert.open();
        else if (disk.kind === "volume") volumeAlert.open();
        else eraseAlert.open();
    }
    function install() {
        if (!disk) return;
        fraction = 0; minutesLeft = -1; step = "installing";
        recovery.install(disk.kind, disk.device);
    }
    // MangoOS's drive icons (Pantry's, as on the desktop).
    function diskIcon(d) {
        return d && d.removable ? "../icons/disk-external.svg" : "../icons/disk-internal.svg";
    }

    // The disks arrive after the page opens: choose the internal one then.
    onDefaultDiskChanged: if (step !== "intro" && step !== "licence" && chosen < 0) chosen = defaultDisk
    Connections {
        target: recovery
        function onProgress(f, s, left) { page.fraction = f; page.stage = s; page.minutesLeft = left; }
        function onFinished(ok, err) {
            if (ok) { page.step = "done"; page.countdown = 10; restartTimer.start(); }
            else if (err === "cancelled") page.back();
            else { page.error = err; page.step = "failed"; }
        }
    }
    Timer {
        id: restartTimer
        interval: 1000; repeat: true
        onTriggered: if (--page.countdown <= 0) { stop(); recovery.restart(); }
    }

    // It opens as a MangoOS window does.
    OpenAnimation { id: opening; target: sheet }
    Component.onCompleted: if (shotPage === "") opening.start()
    RectangularShadow {
        anchors.fill: sheet
        scale: sheet.scale
        opacity: sheet.opacity
        radius: sheet.radius
        blur: 30
        offset.y: 6
        color: Qt.rgba(0, 0, 0, 0.5)
    }
    Rectangle {
        id: sheet
        x: Math.round((parent.width - width) / 2)
        y: Math.round(win.windowTop(height))
        width: 818; height: 642
        radius: 12
        color: "#131313"
        border.color: Qt.rgba(1, 1, 1, 0.13)

        readonly property bool big: page.step === "intro"
        MangoBadge {
            x: (parent.width - width) / 2
            y: sheet.big ? 133 : 84
            size: sheet.big ? 269 : 164
        }
        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            y: (sheet.big ? 458 : 280) - height / 2
            text: "MangoOS"
            font.family: Theme.font
            font.pixelSize: 25
            font.weight: Font.Bold
            color: "#e6e6e6"
        }
        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            y: (sheet.big ? 506 : 328) - height / 2
            width: 760
            horizontalAlignment: Text.AlignHCenter
            wrapMode: Text.Wrap
            text: ({
                intro: qsTr("To set up the installation of MangoOS, click Continue."),
                licence: qsTr("To continue installing the software, you must agree to the terms of the software licence agreement."),
                disk: !page.disk || page.disk.kind === "disk"
                      ? qsTr("Select the disk where you want to install MangoOS. It will be erased.")
                      : page.disk.kind === "alongside"
                      ? (page.others(page.disk) ? qsTr("MangoOS will be installed in the free space on “%1”, next to %2.").arg(page.driveOf(page.disk)).arg(page.others(page.disk))
                                                : qsTr("MangoOS will be installed in the free space on “%1”.").arg(page.driveOf(page.disk)))
                      : qsTr("MangoOS will be installed on the volume “%1”, keeping your layout.").arg(page.diskName(page.disk)),
                installing: qsTr("MangoOS will be installed %1.").arg(page.where(page.disk)),
                done: qsTr("MangoOS has been installed %1.").arg(page.where(page.disk)),
                failed: qsTr("MangoOS couldn't be installed %1.").arg(page.where(page.disk))
            })[page.step]
            font.family: Theme.font
            font.pixelSize: 14
            color: "#e6e6e6"
        }

        // The licence.
        Item {
            visible: page.step === "licence"
            Rectangle {
                x: 113; y: 350
                width: 591; height: 164
                color: "#0d0d0d"
                border.color: Qt.rgba(1, 1, 1, 0.10)
                Flickable {
                    anchors.fill: parent
                    anchors.margins: 1
                    anchors.leftMargin: 22; anchors.rightMargin: 12
                    contentHeight: licenceText.height + 16
                    clip: true
                    boundsBehavior: Flickable.StopAtBounds
                    Text {
                        id: licenceText
                        y: 8
                        width: parent.width - 8
                        wrapMode: Text.Wrap
                        lineHeight: 1.08
                        font.family: Theme.font
                        font.pixelSize: 12
                        font.weight: Font.Bold
                        color: "#d8d8d8"
                        text: "MANGOOS\nSOFTWARE LICENCE AGREEMENT FOR MANGOOS\n\n"
                            + "PLEASE READ THIS SOFTWARE LICENCE AGREEMENT CAREFULLY BEFORE USING THE SOFTWARE. BY USING THE SOFTWARE, YOU ARE AGREEING TO BE BOUND BY THE TERMS OF THIS LICENCE.\n\n"
                            + "MANGOOS IS FREE SOFTWARE: YOU CAN REDISTRIBUTE IT AND/OR MODIFY IT UNDER THE TERMS OF THE GNU GENERAL PUBLIC LICENSE AS PUBLISHED BY THE FREE SOFTWARE FOUNDATION, EITHER VERSION 3 OF THE LICENSE, OR (AT YOUR OPTION) ANY LATER VERSION.\n\n"
                            + "MANGOOS IS DISTRIBUTED IN THE HOPE THAT IT WILL BE USEFUL, BUT WITHOUT ANY WARRANTY; WITHOUT EVEN THE IMPLIED WARRANTY OF MERCHANTABILITY OR FITNESS FOR A PARTICULAR PURPOSE. SEE THE GNU GENERAL PUBLIC LICENSE FOR MORE DETAILS.\n\n"
                            + "MANGOOS IS BUILT ON BAZZITE, WHICH IS BUILT ON FEDORA LINUX, AND USES KDE PLASMA. EACH OF THEIR PACKAGES IS COVERED BY ITS OWN LICENCE, MOSTLY FREE AND OPEN SOURCE LICENCES SUCH AS THE GPL, LGPL, MIT AND APACHE LICENCES. THE LICENCE OF EVERY INSTALLED PACKAGE CAN BE FOUND IN /usr/share/licenses.\n\n"
                            + "YOU SHOULD HAVE RECEIVED A COPY OF THE GNU GENERAL PUBLIC LICENSE ALONG WITH MANGOOS. IF NOT, SEE HTTPS://WWW.GNU.ORG/LICENSES/."
                    }
                }
            }
            Text {
                x: 0; width: 818
                y: 522
                horizontalAlignment: Text.AlignHCenter
                lineHeight: 1.15
                text: qsTr("A copy of the licences will be saved on your system and can be found in\nAbout This Computer after installation. MangoOS's own is also posted at https://github.com/cuadra8998/MangoOS")
                font.family: Theme.font
                font.pixelSize: 10
                color: "#bdbdbd"
            }
        }

        // The disks to choose from.
        Row {
            visible: page.step === "disk"
            anchors.horizontalCenter: parent.horizontalCenter
            y: 393
            spacing: 26
            Repeater {
                model: page.targets
                Item {
                    id: diskItem
                    required property var modelData
                    required property int index
                    width: 132; height: 150
                    Image {
                        visible: !split.visible
                        x: (parent.width - 86) / 2
                        width: 86; height: 86
                        source: page.diskIcon(diskItem.modelData)
                        sourceSize: Qt.size(172, 172)
                        opacity: page.chosen < 0 || page.chosen === diskItem.index ? 1 : 0.45
                    }
                    // Alongside another system: half MangoOS, half it.
                    SplitIcon {
                        id: split
                        visible: diskItem.modelData.kind === "alongside" && page.others(diskItem.modelData) !== ""
                        x: (parent.width - 86) / 2
                        y: 3
                        size: 80
                        system: (diskItem.modelData.systems || []).indexOf("Windows") >= 0 ? "Windows" : "Linux"
                        opacity: page.chosen < 0 || page.chosen === diskItem.index ? 1 : 0.45
                    }
                    Column {
                        y: 98
                        width: parent.width
                        opacity: page.chosen < 0 || page.chosen === diskItem.index ? 1 : 0.45
                        Text {
                            anchors.horizontalCenter: parent.horizontalCenter
                            text: page.diskName(diskItem.modelData)
                            font.family: Theme.font
                            font.pixelSize: 13
                            font.weight: Font.Medium
                            color: "#e6e6e6"
                        }
                        Text {
                            anchors.horizontalCenter: parent.horizontalCenter
                            text: page.details(diskItem.modelData)[0]
                            font.family: Theme.font
                            font.pixelSize: 9
                            font.weight: Font.Bold
                            color: "#d0d0d0"
                        }
                        Text {
                            anchors.horizontalCenter: parent.horizontalCenter
                            text: page.details(diskItem.modelData)[1]
                            font.family: Theme.font
                            font.pixelSize: 9
                            font.weight: Font.Bold
                            color: "#d0d0d0"
                        }
                    }
                    MouseArea {
                        anchors.fill: parent
                        onClicked: page.chosen = diskItem.index
                        onDoubleClicked: { page.chosen = diskItem.index; page.confirm(); }
                    }
                }
            }
        }
        Text {
            visible: page.step === "disk" && page.targets.length === 0
            anchors.horizontalCenter: parent.horizontalCenter
            y: 440
            text: qsTr("No disk can be found to install MangoOS on.")
            font.family: Theme.font
            font.pixelSize: 13
            color: "#a3a3a3"
        }

        // Installing: the disk, the bar and the time left.
        Item {
            visible: page.step === "installing" || page.step === "done" || page.step === "failed"
            Image {
                visible: !installSplit.visible
                x: (818 - 82) / 2; y: 371
                width: 82; height: 82
                source: page.diskIcon(page.disk)
                sourceSize: Qt.size(164, 164)
            }
            SplitIcon {
                id: installSplit
                visible: !!page.disk && page.disk.kind === "alongside" && page.others(page.disk) !== ""
                x: (818 - 76) / 2; y: 374
                size: 76
                system: page.disk && (page.disk.systems || []).indexOf("Windows") >= 0 ? "Windows" : "Linux"
            }
            Text {
                x: 0; width: 818
                y: 469 - height / 2
                horizontalAlignment: Text.AlignHCenter
                text: page.diskName(page.disk)
                font.family: Theme.font
                font.pixelSize: 13
                font.weight: Font.Medium
                color: "#e6e6e6"
            }
            Rectangle {
                visible: page.step === "installing"
                x: (818 - 309) / 2; y: 496
                width: 309; height: 5
                radius: 2.5
                color: Qt.rgba(1, 1, 1, 0.16)
                Rectangle {
                    width: Math.max(parent.height, parent.width * page.fraction)
                    height: parent.height
                    radius: parent.radius
                    color: "#1a73e8"
                    Behavior on width { NumberAnimation { duration: 400 } }
                }
            }
            Text {
                x: 60; width: 698
                y: 513
                horizontalAlignment: Text.AlignHCenter
                wrapMode: Text.Wrap
                text: page.step === "done" ? qsTr("Your computer will restart in %1 seconds.").arg(page.countdown)
                    : page.step === "failed" ? page.error
                    : page.minutesLeft === -2 ? qsTr("Calculating time remaining…")
                    : page.minutesLeft < 0 ? qsTr("Preparing…")
                    : page.minutesLeft === 1 ? qsTr("About a minute remaining")
                    : qsTr("About %1 minutes remaining").arg(page.minutesLeft)
                font.family: Theme.font
                font.pixelSize: 12
                color: "#e6e6e6"
            }
        }

        // The buttons, centred at the bottom.
        Row {
            anchors.horizontalCenter: parent.horizontalCenter
            y: 580
            spacing: 8
            PushButton {
                visible: page.step === "licence" || page.step === "disk"
                text: page.step === "licence" ? qsTr("Disagree") : qsTr("Back")
                onClicked: page.step === "licence" ? page.back() : page.step = "licence"
            }
            PushButton {
                visible: page.step !== "installing"
                primary: page.step === "intro" || page.step === "done"
                usable: page.step !== "disk" || page.chosen >= 0
                text: ({ intro: qsTr("Continue"), licence: qsTr("Agree"), disk: qsTr("Install"),
                         done: qsTr("Restart"), failed: qsTr("Quit") })[page.step] || ""
                onClicked: {
                    if (page.step === "intro") page.step = "licence";
                    else if (page.step === "licence") agreeSheet.open();
                    else if (page.step === "disk") page.confirm();
                    else if (page.step === "done") recovery.restart();
                    else page.back();
                }
            }
            PushButton {
                visible: page.step === "installing"
                text: qsTr("Cancel")
                onClicked: cancelAlert.open()
            }
        }
    }

    Alert {
        id: agreeSheet
        backdrop: sheet
        title: qsTr("I have read and agree to the terms of the software licence agreement.")
        buttons: [{ text: qsTr("Agree"), primary: true }, { text: qsTr("Disagree") }]
        onChosen: index => { close(); if (index === 0) { page.step = "disk"; page.chosen = page.defaultDisk; } }
    }
    // Before anything is erased: what happens to the disk, and where to go
    // for a layout of one's own.
    Alert {
        id: eraseAlert
        backdrop: sheet
        title: page.disk ? qsTr("Erase “%1” and install?").arg(page.diskName(page.disk)) : ""
        text: !page.disk ? ""
            : (page.others(page.disk)
               ? qsTr("Everything on “%1” (%2) will be erased, %3 too, and it will be set up with MangoOS’s automatic layout. This can’t be undone.\n\nTo keep %3, install alongside it in free space (make some in Disk Utility). To choose your own layout, use Disk Utility first.")
                     .arg(page.driveOf(page.disk)).arg(recovery.sizeText(page.disk.size)).arg(page.others(page.disk))
               : qsTr("Everything on “%1” (%2) will be erased, and it will be set up with MangoOS’s automatic layout. This can’t be undone.\n\nTo choose your own layout, use Disk Utility first.")
                     .arg(page.driveOf(page.disk)).arg(recovery.sizeText(page.disk.size)))
        buttons: [{ text: qsTr("Erase and Install"), destructive: true },
                  { text: qsTr("Open Disk Utility") },
                  { text: qsTr("Cancel") }]
        onChosen: index => {
            close();
            if (index === 0) page.install();
            else if (index === 1) page.open("diskutility");
        }
    }
    // Alongside another system: nothing on the disk is erased.
    Alert {
        id: alongsideAlert
        backdrop: sheet
        title: page.disk ? (page.others(page.disk) ? qsTr("Install MangoOS alongside %1?").arg(page.others(page.disk))
                                                   : qsTr("Install MangoOS in the free space?")) : ""
        text: page.disk ? qsTr("MangoOS will be installed in the %1 of free space on “%2”. Nothing on the disk is erased%3.\n\nTo choose which system starts up, press the computer’s boot menu key (such as F12) as it starts.")
                              .arg(recovery.sizeText(page.disk.size)).arg(page.driveOf(page.disk))
                              .arg(page.others(page.disk) ? qsTr(": %1 and its files stay").arg(page.others(page.disk)) : "") : ""
        buttons: [{ text: qsTr("Install"), primary: true }, { text: qsTr("Cancel") }]
        onChosen: index => { close(); if (index === 0) page.install(); }
    }
    // A volume of one's own (Disk Utility): only that volume is erased.
    Alert {
        id: volumeAlert
        backdrop: sheet
        title: page.disk ? qsTr("Erase the volume “%1” and install?").arg(page.diskName(page.disk)) : ""
        text: page.disk ? qsTr("MangoOS will be installed on “%1” (%2, %3) with the layout you made in Disk Utility. Everything on this volume will be erased; the disk’s other volumes are kept.")
                              .arg(page.diskName(page.disk)).arg(page.disk.device.replace("/dev/", "")).arg(recovery.sizeText(page.disk.size)) : ""
        buttons: [{ text: qsTr("Erase Volume and Install"), destructive: true }, { text: qsTr("Cancel") }]
        onChosen: index => { close(); if (index === 0) page.install(); }
    }
    Alert {
        id: cancelAlert
        backdrop: sheet
        title: qsTr("Are you sure you want to cancel installation of MangoOS?")
        text: qsTr("The disk will be left empty. When you're ready to install, select “Install MangoOS” in Recovery and “Continue” again.")
        buttons: [{ text: qsTr("Continue Installing"), primary: true }, { text: qsTr("Quit") }]
        onChosen: index => { close(); if (index === 1) recovery.cancel(); }
    }
}
