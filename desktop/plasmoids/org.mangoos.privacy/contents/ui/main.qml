// SPDX-License-Identifier: GPL-3.0-or-later
// MangoOS: macOS 26's privacy indicators in the menu bar.
//
// part "pills" (just before Wi-Fi): a coloured capsule for each thing in
// use: indigo with a screen and a person while an app shares the screen,
// orange with a microphone, green with a video camera.
// part "dot" (just after Control Center): one small dot, green over orange,
// as macOS shows only one.
//
// Measured on macOS 26 (screen recording of the menu bar, 3 px per point,
// Apple's own Edge Light shot, and two of screen sharing): capsules
// 22 x 37 pt, fully round, 5.3 pt apart; the dot 3.7 pt, 5.7 pt after
// Control Center's symbol.
//
// The data: apps recording from a microphone (Plasma's volume library),
// cameras that are running (KPipeWire's monitor, as Plasma's own camera
// indicator uses, plus apps that open a real camera device themselves, as
// Firefox and OBS do, which PipeWire never sees), and screen sharing from
// KDE's screen sharing portal (its "Screen casting" status item, which the
// menu bar's tray leaves out; Plasma's own window previews use screen casts too,
// so the casts themselves can't tell).
import QtQuick
import QtQuick.Layouts
import org.kde.plasma.plasmoid
import org.kde.kirigami as Kirigami
import org.kde.plasma.core as PlasmaCore
import org.kde.plasma.private.volume as PA
import org.kde.pipewire.monitor as Monitor
import org.kde.plasma.workspace.dbus as DBus
import org.kde.plasma.plasma5support as P5Support

PlasmoidItem {
    id: root
    Plasmoid.backgroundHints: PlasmaCore.Types.NoBackground
    Plasmoid.title: i18n("Privacy Indicators")
    readonly property bool dotPart: Plasmoid.configuration.part === "dot"

    // ---- What is in use ----
    PA.SourceOutputModel { id: recordings }
    PA.SourceModel { id: sources }
    Monitor.MediaMonitor { id: cameras; role: Monitor.MediaRole.Camera }

    // Apps recording from a microphone. Peak meters (volume levels in
    // Plasma's and other mixers) and recordings of what the speakers play
    // don't count (macOS has no indicator for those either).
    property var micApps: []
    function refresh(): void {
        const monitors = {};
        for (let i = 0; i < sources.rowCount(); i++) {
            const s = sources.data(sources.index(i, 0), sources.role("PulseObject"));
            if (s) monitors[s.index] = /\.monitor$/.test(s.name);
        }
        const mic = [];
        for (let i = 0; i < recordings.rowCount(); i++) {
            const o = recordings.data(recordings.index(i, 0), recordings.role("PulseObject"));
            if (!o || o.virtualStream) continue;
            const p = o.properties || {};
            if (p["resample.peaks"] === "true" || p["stream.monitor"] === "true"
                || p["application.id"] === "org.PulseAudio.pavucontrol")
                continue;
            const name = p["application.name"] || (o.client ? o.client.name : "") || o.name;
            if (p["stream.capture.sink"] === "true" || monitors[o.deviceIndex] === true)
                continue;
            if (!mic.includes(name)) mic.push(name);
        }
        micApps = mic;
    }
    Connections { target: recordings; function onRowsInserted() { refresh() } function onRowsRemoved() { refresh() } function onModelReset() { refresh() } function onDataChanged() { refresh() } }
    Connections { target: sources; function onRowsInserted() { refresh() } function onRowsRemoved() { refresh() } }
    Component.onCompleted: refresh()

    readonly property bool micOn: micApps.length > 0
    // Apps holding a real camera open themselves (PipeWire's own use is the
    // monitor's; virtual cameras like OBS's don't count): ../code/camera-apps.sh,
    // every 2 s.
    property var cameraApps: []
    P5Support.DataSource {
        engine: "executable"
        interval: 2000
        connectedSources: ["sh '" + decodeURIComponent(Qt.resolvedUrl("../code/camera-apps.sh").toString().replace(/^file:\/\//, "")) + "'"]
        onNewData: (source, data) => {
            const apps = String(data.stdout || "").split("\n").filter(a => a.length > 0);
            if (JSON.stringify(apps) !== JSON.stringify(root.cameraApps)) root.cameraApps = apps;
        }
    }
    readonly property bool cameraOn: cameras.runningCount > 0 || cameraApps.length > 0
    property bool screenOn: false

    // The portal's status item comes and goes with the sharing session.
    function checkSharing(): void {
        const reply = DBus.SessionBus.asyncCall({service: "org.kde.StatusNotifierWatcher", path: "/StatusNotifierWatcher",
            iface: "org.freedesktop.DBus.Properties", member: "Get",
            arguments: ["org.kde.StatusNotifierWatcher", "RegisteredStatusNotifierItems"], signature: "(ss)"});
        reply.finished.connect(() => {
            const items = reply.isError ? [] : (reply.value || []);
            let pending = items.length, found = false;
            if (pending === 0) { screenOn = false; return; }
            for (const item of items) {
                const slash = item.indexOf("/");
                const id = DBus.SessionBus.asyncCall({service: item.slice(0, slash), path: item.slice(slash),
                    iface: "org.freedesktop.DBus.Properties", member: "Get",
                    arguments: ["org.kde.StatusNotifierItem", "Id"], signature: "(ss)"});
                id.finished.connect(() => {
                    const v = id.isError ? "" : String(id.value && id.value.value !== undefined ? id.value.value : id.value);
                    if (v.startsWith("xdg-desktop-portal")) found = true;
                    if (--pending === 0) screenOn = found;
                });
            }
        });
    }
    Timer { interval: 1500; running: true; repeat: true; triggeredOnStart: true; onTriggered: root.checkSharing() }

    // Location: GeoClue (the system's location service) says while any app
    // is using the location. Asked only while it runs, so this never starts it.
    property bool locationOn: false
    function checkLocation(): void {
        const owner = DBus.SystemBus.asyncCall({service: "org.freedesktop.DBus", path: "/org/freedesktop/DBus",
            iface: "org.freedesktop.DBus", member: "NameHasOwner", arguments: ["org.freedesktop.GeoClue2"], signature: "(s)"});
        owner.finished.connect(() => {
            if (owner.isError || !owner.value) { locationOn = false; return; }
            const use = DBus.SystemBus.asyncCall({service: "org.freedesktop.GeoClue2", path: "/org/freedesktop/GeoClue2/Manager",
                iface: "org.freedesktop.DBus.Properties", member: "Get",
                arguments: ["org.freedesktop.GeoClue2.Manager", "InUse"], signature: "(ss)"});
            use.finished.connect(() => {
                const v = use.isError ? false : (use.value && use.value.value !== undefined ? use.value.value : use.value);
                locationOn = v === true;
            });
        });
    }
    Timer { interval: 2000; running: root.dotPart; repeat: true; triggeredOnStart: true; onTriggered: root.checkLocation() }

    // ---- Look ----
    readonly property color orange: Qt.rgba(243 / 255, 147 / 255, 6 / 255, 1)
    readonly property color green: Qt.rgba(112 / 255, 215 / 255, 113 / 255, 1)
    readonly property color indigo: Qt.rgba(94 / 255, 92 / 255, 230 / 255, 1)
    readonly property real pillHeight: 22
    readonly property real pillGap: 5.3
    // The menu bar puts 4 pt between items and Wi-Fi's symbol is 11.7 pt
    // into its button, so the capsules reach 3.3 pt past this item to leave
    // macOS's 12.3 pt before the next symbol.
    readonly property real trailing: -3.3

    preferredRepresentation: fullRepresentation
    compactRepresentation: null
    fullRepresentation: dotPart ? dotView : pillsView

    Component {
        id: pillsView
        Item {
            readonly property real contentWidth: row.implicitWidth
            implicitWidth: contentWidth > 0.5 ? Math.max(0, contentWidth - root.pillGap + root.trailing) : 0
            Layout.minimumWidth: implicitWidth
            Layout.preferredWidth: implicitWidth
            Layout.maximumWidth: implicitWidth
            Layout.fillHeight: true
            visible: implicitWidth > 0.5
            Row {
                id: row
                x: -root.pillGap / 2
                anchors.verticalCenter: parent.verticalCenter
                Pill {
                    shown: root.screenOn; fill: root.indigo; pillWidth: 37
                    glyph: Qt.resolvedUrl("../icons/screen-sharing.svg"); glyphWidth: 38 * 22 / 48; glyphHeight: 26 * 22 / 48
                    tip: i18n("Screen Sharing")
                }
                Pill {
                    shown: root.micOn; fill: root.orange; pillWidth: 37
                    glyph: Qt.resolvedUrl("../icons/mic.svg"); glyphWidth: 28 / 3; glyphHeight: 40 / 3; glyphDy: 0.5
                    tip: i18n("Microphone: %1", root.micApps.join(", "))
                }
                Pill {
                    shown: root.cameraOn; fill: root.green; pillWidth: 37
                    glyph: Qt.resolvedUrl("../icons/video.svg"); glyphWidth: 47 / 3; glyphHeight: 26 / 3
                    tip: root.cameraApps.length > 0 ? i18n("Camera: %1", root.cameraApps.join(", ")) : i18n("Camera in use")
                }
            }
        }
    }

    component Pill: Item {
        id: pill
        property bool shown: false
        property color fill
        property real pillWidth: 37
        property url glyph
        property real glyphWidth
        property real glyphHeight
        property real glyphDy: 0
        property string tip
        // Comes and goes on the menu bar's spring, as Tahoe's icons do.
        property real reveal: shown ? 1 : 0
        Behavior on reveal { SpringAnimation { spring: 4.5; damping: 0.3; epsilon: 0.005 } }
        width: (pillWidth + root.pillGap) * Math.max(0, reveal)
        height: root.pillHeight
        visible: reveal > 0.01
        Rectangle {
            anchors.centerIn: parent
            width: pill.pillWidth
            height: root.pillHeight
            radius: height / 2
            color: pill.fill
            scale: 0.55 + 0.45 * Math.min(1.15, pill.reveal)
            opacity: Math.min(1, pill.reveal)
            Image {
                anchors.centerIn: parent
                anchors.verticalCenterOffset: pill.glyphDy
                width: pill.glyphWidth
                height: pill.glyphHeight
                sourceSize: Qt.size(Math.ceil(width * 4), Math.ceil(height * 4))
                source: pill.glyph
                smooth: true
            }
        }
        PlasmaCore.ToolTipArea {
            anchors.fill: parent
            location: Plasmoid.location
            mainText: pill.tip
        }
    }

    Component {
        id: dotView
        Item {
            // macOS has the dot 5.7 pt after Control Center's symbol and the
            // clock 17 pt after it. Here the symbol ends 8.8 pt before its
            // button, then the bar's 4 pt gap, so the dot is drawn back over
            // that space. The item stands in for the bar's 1 pt spacer before
            // the clock and grows 2.7 pt while the dot shows (the rest of
            // macOS's room for it is already there).
            // macOS 13.3 and later: the location arrow, also just after
            // Control Center's symbol, while an app uses the location (Apple's
            // "Control access to the location of your Mac"); after the dot when
            // both show. About 8 pt, the bar's own ink.
            readonly property bool on: root.cameraOn || root.micOn
            property real reveal: on ? 1 : 0
            Behavior on reveal { SpringAnimation { spring: 4.5; damping: 0.3; epsilon: 0.005 } }
            property real arrowReveal: root.locationOn ? 1 : 0
            Behavior on arrowReveal { SpringAnimation { spring: 4.5; damping: 0.3; epsilon: 0.005 } }
            readonly property real arrowX: 5.7 - 8.83 - 4 + (on ? 3.7 + 3.3 : 0)
            // The room before the clock grows by what the dot or arrow needs
            // (as for the dot: 2.7 pt after it).
            implicitWidth: Math.max(1 + 2.7 * Math.max(0, reveal), 1 + (arrowX + 8 + 2.7) * Math.max(0, arrowReveal))
            Layout.minimumWidth: implicitWidth
            Layout.preferredWidth: implicitWidth
            Layout.maximumWidth: implicitWidth
            Layout.fillHeight: true
            Rectangle {
                visible: parent.reveal > 0.01
                anchors.verticalCenter: parent.verticalCenter
                x: 5.7 - 8.83 - 4
                width: 3.7
                height: width
                radius: width / 2
                color: root.cameraOn ? root.green : root.orange
                opacity: Math.min(1, parent.reveal)
            }
            // A navigation arrow pointing up and to the right, in the bar's ink.
            // Panel Colorizer sets "color" on what it recolours in the bar.
            Canvas {
                visible: parent.arrowReveal > 0.01
                anchors.verticalCenter: parent.verticalCenter
                x: parent.arrowX
                width: 8
                height: 8
                opacity: Math.min(1, parent.arrowReveal)
                property color color: Kirigami.Theme.textColor
                onColorChanged: requestPaint()
                onPaint: {
                    const c = getContext("2d");
                    c.reset();
                    c.fillStyle = color;
                    c.beginPath();
                    c.moveTo(8, 0);          // tip
                    c.lineTo(3.6, 8);        // down the right side
                    c.lineTo(3.3, 4.7);      // notch
                    c.lineTo(0, 4.4);        // out to the left
                    c.closePath();
                    c.fill();
                }
            }
        }
    }
}
