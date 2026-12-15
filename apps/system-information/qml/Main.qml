// SPDX-License-Identifier: GPL-3.0-or-later
// MangoOS System Information, laid over macOS 26's System Report (points):
// a 910 x 602 window; the traffic lights at 9; a floating glass sidebar
// (8, 32, 202 wide, 8 from the bottom) with the Hardware, Network and
// Software tree on 15-point rows; the computer's name as the title at 226;
// the report on 13-point rows; a path bar 30 points tall at the bottom.
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Effects
import QtQuick.Shapes as Shapes
import QtQuick.Window
import org.kde.kirigami as Kirigami
import org.kde.mac.tahoe.launcher as Native

QQC2.ApplicationWindow {
    id: window
    title: i18nc("@title", "System Information")
    width: 910
    height: 602
    minimumWidth: 640
    minimumHeight: 400
    visible: true
    flags: Qt.Window | Qt.FramelessWindowHint
    color: "transparent"

    function i18nc(ctx, s) { return s; }
    function i18n(s) { return s; }

    // macOS 26 gives title-bar-only windows smaller corners than toolbar ones:
    // 16 points here (MangoOS's KWin corners, 26, skip this window).
    readonly property int radius: visibility === Window.Maximized ? 0 : 16
    readonly property bool dark: Kirigami.ColorUtils.brightnessForColor(Kirigami.Theme.backgroundColor) === Kirigami.ColorUtils.Dark
    readonly property color ink: dark ? "white" : Qt.rgba(0, 0, 0, 0.88)
    // macOS 26 dark: body 28, toolbar and path bar 31, title 152 grey; light: all white, title 51
    readonly property color bodyColor: dark ? Qt.rgba(28 / 255, 28 / 255, 28 / 255, 1) : "white"
    readonly property color barColor: dark ? Qt.rgba(31 / 255, 33 / 255, 35 / 255, 1) : "white"
    readonly property color titleColor: dark ? Qt.rgba(1, 1, 1, 0.6) : Qt.rgba(0, 0, 0, 0.8)
    readonly property color sideInk: dark ? Qt.rgba(1, 1, 1, 0.93) : Qt.rgba(0, 0, 0, 0.8)
    readonly property real sidebarX: 8
    readonly property real sidebarY: 32
    readonly property real sidebarWidth: 202

    // ---- The tree (macOS's categories that mean something on this computer) -------------------
    readonly property var categories: [
        { id: "hardware", title: "Hardware", kids: [
            ["ata", "ATA"], ["audio", "Audio"], ["bluetooth", "Bluetooth"], ["camera", "Camera"],
            ["cardreader", "Card Reader"], ["controller", "Controller"], ["diagnostics", "Diagnostics"],
            ["discburning", "Disc Burning"], ["ethernet", "Ethernet"], ["fibrechannel", "Fibre Channel"],
            ["graphics", "Graphics/Displays"], ["memory", "Memory"], ["nvme", "NVMExpress"], ["pci", "PCI"],
            ["parallelscsi", "Parallel SCSI"], ["power", "Power"], ["printers", "Printers"], ["sas", "SAS"],
            ["sata", "SATA"], ["spi", "SPI"], ["storage", "Storage"], ["thunderbolt", "Thunderbolt/USB4"],
            ["usb", "USB"] ] },
        { id: "network", title: "Network", kids: [
            ["firewall", "Firewall"], ["locations", "Locations"], ["volumes", "Volumes"], ["wifi", "Wi-Fi"] ] },
        { id: "software", title: "Software", kids: [
            ["accessibility", "Accessibility"], ["applications", "Applications"], ["developer", "Developer"],
            ["disabledsoftware", "Disabled Software"], ["extensions", "Extensions"], ["fonts", "Fonts"],
            ["frameworks", "Frameworks"], ["installations", "Installations"], ["language", "Language & Region"],
            ["logs", "Logs"], ["printersoftware", "Printer Software"], ["smartcards", "SmartCards"],
            ["startup", "Startup Items"] ] },
    ]
    property var collapsed: ({})
    readonly property var rows: {
        const out = [];
        for (const top of categories) {
            out.push({ id: top.id, title: top.title, top: true, parentTitle: "" });
            if (!collapsed[top.id])
                for (const k of top.kids) out.push({ id: k[0], title: k[1], top: false, parentTitle: top.title });
        }
        return out;
    }
    property string current: "hardware"
    readonly property var currentRow: rows.find(r => r.id === current) || { title: "Hardware", top: true, parentTitle: "" }
    property var report: []
    property bool loading: true

    function select(id) {
        current = id;
        loading = true;
        reports.load(id);
    }
    Connections {
        target: reports
        function onReady(id, data) {
            if (id !== window.current) return;
            window.report = window.flatten(data || []);
            window.loading = false;
        }
    }
    Component.onCompleted: {
        const start = String(startSection || "");
        select(rows.some(r => r.id === start) ? start : "hardware");
    }

    // ---- Report layout ------------------------------------------------------------------------
    // macOS: a bold top-level heading has a blank line after it and after its group; under a bold
    // heading lines step in 6 points, under a plain one 20 (a bold heading
    // under a plain one, 14); each run of lines has its own value column.
    FontMetrics { id: reportFont; font.pixelSize: 11 }
    FontMetrics { id: reportBold; font.pixelSize: 11; font.weight: Font.Bold }
    function flatten(nodes) {
        const out = [];
        const walk = (list, x, depth, parentBold) => {
            let i = 0;
            while (i < list.length) {
                const n = list[i];
                if (n.kids) {
                    const hx = depth === 0 ? x : x + (parentBold ? 6 : (n.bold ? 14 : 20));
                    out.push({ kind: "heading", text: n.k, x: hx, bold: !!n.bold });
                    if (depth === 0 && n.bold) out.push({ kind: "blank" });
                    walk(n.kids, hx, depth + 1, !!n.bold);
                    if (depth === 0 && n.bold && i < list.length - 1) out.push({ kind: "blank" });
                    i++;
                    continue;
                }
                // a run of lines: one value column for all of them
                let j = i;
                while (j < list.length && !list[j].kids) j++;
                const lx = depth === 0 ? x : x + (parentBold ? 6 : 20);
                let keyW = 0;
                for (let m = i; m < j; m++) keyW = Math.max(keyW, reportFont.advanceWidth(list[m].k + ":"));
                for (let m = i; m < j; m++)
                    out.push({ kind: "line", text: list[m].k + ":", value: list[m].v, x: lx, vx: lx + keyW + 8 });
                i = j;
            }
        };
        walk(nodes, 0, 0, false);
        return out;
    }

    // ---- The window ---------------------------------------------------------------------------
    Native.ControlGlass {
        window: window
        maskWindow: false
        surfaces: [{ x: window.sidebarX, y: window.sidebarY, width: window.sidebarWidth, height: window.height - window.sidebarY - 8, radius: 18 }]
    }
    function roundedRect(x, y, w, h, r) {
        return `M ${x + r} ${y} H ${x + w - r} A ${r} ${r} 0 0 1 ${x + w} ${y + r} V ${y + h - r}`
             + ` A ${r} ${r} 0 0 1 ${x + w - r} ${y + h} H ${x + r} A ${r} ${r} 0 0 1 ${x} ${y + h - r}`
             + ` V ${y + r} A ${r} ${r} 0 0 1 ${x + r} ${y} Z`;
    }
    // The body, opaque, with the sidebar cut out so the glass shows through.
    Shapes.Shape {
        anchors.fill: parent
        preferredRendererType: Shapes.Shape.CurveRenderer
        Shapes.ShapePath {
            fillColor: window.barColor
            strokeColor: "transparent"
            fillRule: Shapes.ShapePath.OddEvenFill
            PathSvg {
                path: window.roundedRect(0, 0, window.width, window.height, window.radius)
                    + " " + window.roundedRect(window.sidebarX, window.sidebarY, window.sidebarWidth, window.height - window.sidebarY - 8, 18)
            }
        }
    }
    // Outline: dark, a black line with a light rim inside it; light, a faint grey line.
    Rectangle {
        anchors.fill: parent
        radius: window.radius
        color: "transparent"
        border.color: window.dark ? Qt.rgba(0, 0, 0, 0.75) : Qt.rgba(0, 0, 0, 0.06)
    }
    Rectangle {
        visible: window.dark
        anchors.fill: parent
        anchors.margins: 1
        radius: window.radius - 1
        color: "transparent"
        border.color: Qt.rgba(1, 1, 1, 0.2)
    }
    // Dark: the report is a shade darker than the toolbar, path bar and sidebar surround.
    Rectangle {
        visible: window.dark
        x: window.sidebarX + window.sidebarWidth; y: 32
        width: window.width - x - 1; height: window.height - 30 - y
        color: window.bodyColor
    }
    Rectangle {
        visible: window.dark
        x: window.sidebarX + window.sidebarWidth; y: 32
        width: window.width - x - 1; height: 3
        gradient: Gradient { GradientStop { position: 0; color: Qt.rgba(0, 0, 0, 0.16) } GradientStop { position: 1; color: "transparent" } }
    }
    // Drag the window by its top, double-click to zoom.
    Item {
        width: parent.width; height: window.sidebarY
        DragHandler { target: null; onActiveChanged: if (active) window.startSystemMove() }
        TapHandler { onDoubleTapped: window.visibility === Window.Maximized ? window.showNormal() : window.showMaximized() }
    }

    // ---- Traffic lights -----------------------------------------------------------------------
    Row {
        x: 9; y: 9
        spacing: 9
        HoverHandler { id: lightsHover }
        Repeater {
            model: [
                { color: "#ff5f57", glyph: "×", action: () => window.close() },
                { color: "#febc2e", glyph: "−", action: () => window.showMinimized() },
                { color: "#28c840", glyph: "+", action: () => window.visibility === Window.Maximized ? window.showNormal() : window.showMaximized() },
            ]
            delegate: Rectangle {
                required property var modelData
                width: 14; height: 14; radius: 7
                color: window.active || lightsHover.hovered ? modelData.color : (window.dark ? Qt.rgba(1, 1, 1, 0.18) : Qt.rgba(0, 0, 0, 0.15))
                Text {
                    anchors.centerIn: parent
                    visible: lightsHover.hovered
                    text: parent.modelData.glyph
                    color: Qt.rgba(0, 0, 0, 0.6)
                    font.pixelSize: 11
                    font.bold: true
                }
                TapHandler { onTapped: parent.modelData.action() }
            }
        }
    }

    // ---- Sidebar ------------------------------------------------------------------------------
    RectangularShadow {
        anchors.fill: sidebarPanel
        radius: sidebarPanel.radius
        blur: 18
        spread: 0
        offset.x: 1
        color: Qt.rgba(0, 0, 0, window.dark ? 0.35 : 0.07)
        z: -1
    }
    Rectangle {
        id: sidebarPanel
        x: window.sidebarX; y: window.sidebarY
        width: window.sidebarWidth
        height: window.height - window.sidebarY - 8
        radius: 18
        // macOS 26's sidebar glass, the same in every MangoOS app: dark, a near-
        // neutral dark gray with a trace of the wallpaper (macOS: 29,34,35 over a
        // lake); light, near-white tinted by the wallpaper (macOS: ~235,249,253).
        // Unfocused, macOS draws the sidebar solid, without the wallpaper
        // (light: 245; selection, traffic lights gray).
        color: window.active ? (window.dark ? Qt.rgba(0.1, 0.105, 0.11, 0.9) : Qt.rgba(0.97, 0.98, 0.99, 0.86))
                             : (window.dark ? Qt.rgba(0.125, 0.13, 0.137, 1) : Qt.rgba(0.96, 0.96, 0.96, 1))
        Behavior on color { ColorAnimation { duration: 180 } }
        Rectangle {   // the rim, drawn over the fill (a border of the panel itself would let the glass through)
            anchors.fill: parent
            radius: parent.radius
            color: "transparent"
            border.color: window.dark ? Qt.rgba(1, 1, 1, 0.14) : Qt.rgba(1, 1, 1, 0.9)
        }
    }
    ListView {
        id: tree
        x: sidebarPanel.x
        y: sidebarPanel.y + 10
        width: sidebarPanel.width
        height: sidebarPanel.height - 10
        clip: true
        model: window.rows
        boundsBehavior: Flickable.StopAtBounds
        keyNavigationEnabled: true
        focus: true
        currentIndex: window.rows.findIndex(r => r.id === window.current)
        Keys.onUpPressed: if (currentIndex > 0) window.select(window.rows[currentIndex - 1].id)
        Keys.onDownPressed: if (currentIndex < count - 1) window.select(window.rows[currentIndex + 1].id)
        Keys.onLeftPressed: { const r = window.rows[currentIndex]; if (r && r.top) { const c = Object.assign({}, window.collapsed); c[r.id] = true; window.collapsed = c; } }
        Keys.onRightPressed: { const r = window.rows[currentIndex]; if (r && r.top) { const c = Object.assign({}, window.collapsed); delete c[r.id]; window.collapsed = c; } }
        QQC2.ScrollBar.vertical: QQC2.ScrollBar { policy: QQC2.ScrollBar.AsNeeded; interactive: false; opacity: tree.moving ? 1 : 0; Behavior on opacity { NumberAnimation { duration: 300 } } }
        delegate: Item {
            id: row
            required property var modelData
            required property int index
            readonly property bool selected: modelData.id === window.current
            width: ListView.view.width
            height: 15
            Rectangle {
                x: 10; width: parent.width - 20
                height: 15; radius: 7.5
                visible: row.selected
                color: tree.activeFocus || window.active ? Qt.lighter(Kirigami.Theme.highlightColor, 1.18) : (window.dark ? Qt.rgba(1, 1, 1, 0.14) : Qt.rgba(0, 0, 0, 0.16))
            }
            // the disclosure chevron
            Shapes.Shape {
                visible: row.modelData.top
                x: 14; y: 4.5
                width: 7; height: 7
                rotation: window.collapsed[row.modelData.id] ? -90 : 0
                Behavior on rotation { NumberAnimation { duration: 120 } }
                preferredRendererType: Shapes.Shape.CurveRenderer
                Shapes.ShapePath {
                    strokeColor: row.selected ? "white" : Qt.rgba(window.ink.r, window.ink.g, window.ink.b, 0.55)
                    strokeWidth: 1.4
                    fillColor: "transparent"
                    capStyle: Shapes.ShapePath.RoundCap
                    joinStyle: Shapes.ShapePath.RoundJoin
                    startX: 0.5; startY: 1.8
                    PathLine { x: 3.5; y: 5 }
                    PathLine { x: 6.5; y: 1.8 }
                }
                TapHandler {
                    onTapped: {
                        const c = Object.assign({}, window.collapsed);
                        if (c[row.modelData.id]) delete c[row.modelData.id]; else c[row.modelData.id] = true;
                        window.collapsed = c;
                    }
                }
            }
            Text {
                x: row.modelData.top ? 28 : 43.5
                anchors.verticalCenter: parent.verticalCenter
                anchors.verticalCenterOffset: -1
                text: row.modelData.title
                font.pixelSize: 11
                color: row.selected ? "white" : window.sideInk
                renderType: Text.QtRendering
            }
            TapHandler {
                onTapped: { tree.forceActiveFocus(); window.select(row.modelData.id); }
                onDoubleTapped: if (row.modelData.top) {
                    const c = Object.assign({}, window.collapsed);
                    if (c[row.modelData.id]) delete c[row.modelData.id]; else c[row.modelData.id] = true;
                    window.collapsed = c;
                }
            }
        }
    }

    // ---- Title: the computer's model, as on macOS ------------------------------------------------
    Text {
        x: 226
        y: 16 - height / 2
        text: reports.identity.model || "Computer"
        font.pointSize: 10.1
        font.weight: Font.Bold
        color: window.titleColor
        renderType: Text.QtRendering
    }

    // ---- The report -----------------------------------------------------------------------------
    Flickable {
        id: page
        x: 226
        y: 43
        width: window.width - x - 12
        height: pathBar.y - y
        clip: true
        contentWidth: width
        contentHeight: lines.height + 20
        boundsBehavior: Flickable.StopAtBounds
        QQC2.ScrollBar.vertical: QQC2.ScrollBar { policy: QQC2.ScrollBar.AsNeeded; interactive: false }
        Column {
            id: lines
            width: page.width - 10
            Repeater {
                model: window.loading ? [] : window.report
                delegate: Item {
                    id: ln
                    required property var modelData
                    width: lines.width
                    height: modelData.kind === "line" ? 13 * Math.max(1, val.lineCount) : 13
                    Text {
                        visible: ln.modelData.kind !== "blank"
                        x: ln.modelData.x || 0
                        height: 13
                        verticalAlignment: Text.AlignVCenter
                        text: ln.modelData.text || ""
                        font.pixelSize: 11
                        font.weight: ln.modelData.bold ? Font.Bold : Font.Normal
                        color: window.ink
                        renderType: Text.QtRendering
                    }
                    Text {
                        id: val
                        visible: ln.modelData.kind === "line"
                        x: ln.modelData.vx || 0
                        width: Math.max(80, parent.width - x)
                        text: ln.modelData.value || ""
                        font.pixelSize: 11
                        lineHeight: 13
                        lineHeightMode: Text.FixedHeight
                        wrapMode: Text.Wrap
                        color: window.ink
                        renderType: Text.QtRendering
                    }
                }
            }
        }
        Text {
            visible: !window.loading && window.report.length === 0
            y: 2
            text: window.currentRow.top ? "" : i18n("No information found.")
            font.pixelSize: 11
            color: Qt.rgba(window.ink.r, window.ink.g, window.ink.b, 0.5)
        }
        QQC2.BusyIndicator {
            visible: window.loading
            running: visible
            x: (page.width - width) / 2; y: 120
            width: 24; height: 24
        }
    }

    // ---- Path bar: computer › section › category ------------------------------------------------
    Item {
        id: pathBar
        x: window.sidebarX + window.sidebarWidth
        y: window.height - 30
        width: window.width - x
        height: 30
        Rectangle {   // dark: a soft shade above the line
            visible: window.dark
            y: -3; width: parent.width; height: 3
            gradient: Gradient { GradientStop { position: 0; color: "transparent" } GradientStop { position: 1; color: Qt.rgba(0, 0, 0, 0.18) } }
        }
        Rectangle {
            width: parent.width; height: 1
            color: window.dark ? Qt.rgba(1, 1, 1, 0.075) : Qt.rgba(0, 0, 0, 0.06)
        }
        Row {
            x: 226 - pathBar.x - 1
            anchors.verticalCenter: parent.verticalCenter
            anchors.verticalCenterOffset: 0.5
            spacing: 5
            Kirigami.Icon {
                width: 12; height: 12
                anchors.verticalCenter: parent.verticalCenter
                source: reports.identity.laptop ? "computer-laptop-symbolic" : "computer-symbolic"
                isMask: true
                color: Qt.rgba(window.ink.r, window.ink.g, window.ink.b, 0.55)
            }
            Repeater {
                model: [reports.identity.computer || "", window.currentRow.parentTitle, window.currentRow.title].filter(s => s)
                delegate: Row {
                    required property string modelData
                    required property int index
                    spacing: 5
                    Text {
                        visible: parent.index > 0
                        anchors.verticalCenter: parent.verticalCenter
                        text: "›"
                        font.pixelSize: 12
                        color: Qt.rgba(window.ink.r, window.ink.g, window.ink.b, 0.5)
                    }
                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: parent.modelData
                        font.pixelSize: 12
                        color: Qt.rgba(window.ink.r, window.ink.g, window.ink.b, 0.6)
                        renderType: Text.QtRendering
                    }
                }
            }
        }
    }

    Shortcut { sequences: [StandardKey.Close, "Ctrl+Q"]; onActivated: window.close() }
    Shortcut {
        sequences: [StandardKey.Copy]
        onActivated: reports.copy(window.report.map(r => r.kind === "blank" ? "" : " ".repeat(Math.round(r.x / 6)) + r.text + (r.value ? " " + r.value : "")).join("\n"))
    }
}
