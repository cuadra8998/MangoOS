// SPDX-License-Identifier: GPL-3.0-or-later
// The floating glass sidebar: traffic lights, then Favorites and Locations.
import QtQuick
import org.kde.ksvg as KSvg
import QtQuick.Controls as QQC2
import org.kde.kirigami as Kirigami

Item {
    id: sidebar
    // "Sidebar icon size" (System Settings > Appearance): small, medium, large.
    property string iconSizeName: String(host.appearance("SidebarIconSize", "medium"))
    Connections { target: host; function onSettingsChanged() { sidebar.iconSizeName = String(host.appearance("SidebarIconSize", "medium")); } }
    // Sizes measured off macOS 26 (Medium: 32-point rows, 19-point symbols).
    readonly property int rowIcon: iconSizeName === "small" ? 16 : iconSizeName === "large" ? 22 : 19
    readonly property int rowHeight: iconSizeName === "small" ? 27 : iconSizeName === "large" ? 38 : 32
    readonly property int rowFont: iconSizeName === "small" ? 12 : iconSizeName === "large" ? 15 : 13  // as wide as macOS's (Inter runs wider than SF Pro)
    property url currentUrl
    signal placeClicked(url url)
    signal localDropRequested(var urls)
    // Pantry Settings > Sidebar: which kinds of entries show. Everything is
    // on for a new user, MangoOS HD under Locations included (MangoOS's
    // chosen default, 2026-12-26; macOS hides hard disks).
    readonly property var defaults: ({})
    function shown(category) {
        if (category === "system") return false;
        return category === "other" || host.setting("Sidebar_" + category, sidebar.defaults[category] ?? true);
    }
    function refresh() {
        const list = places.sidebar().filter(e => shown(e.category) && (!e.tag || host.setting("TagShown_" + e.tag, true)));
        // LocalDrop leads the Favorites, as AirDrop does.
        if (shown("localdrop"))
            list.unshift({ section: qsTr("Favorites"), name: qsTr("LocalDrop"), url: "localdrop:", localdrop: true,
                           iconName: "", iconSource: "qrc:/qml/icons/localdrop.svg", row: -1, ejectable: false,
                           mountable: false, category: "localdrop" });
        entries = list;
    }
    property var entries: []
    Component.onCompleted: refresh()
    Connections { target: places; function onSidebarChanged() { sidebar.refresh(); } }

    // ---- Drives that aren't mounted yet ---------------------------------------------
    // Clicking one mounts it, then opens it once it's ready (as on macOS).
    property int pendingOpenRow: -1
    function openPlace(entry) {
        if (entry.tag) { placeClicked(host.tagFolder(entry.tag)); return; }
        if (entry.mountable) { mountPlace(entry, true); return; }
        placeClicked(entry.url);
    }
    function mountPlace(entry, openAfter) {
        pendingOpenRow = openAfter ? entry.row : -1;
        places.mount(entry.row);
    }
    Connections {
        target: places
        function onVolumeMounted(row, url) {
            if (row !== sidebar.pendingOpenRow) return;
            sidebar.pendingOpenRow = -1;
            sidebar.placeClicked(url);
        }
        function onMountFailed(message) {
            sidebar.pendingOpenRow = -1;
            mountError.text = message;
            mountError.open();
        }
    }
    Connections { target: host; function onSettingsChanged() { sidebar.refresh(); } }

    // ---- Traffic lights -------------------------------------------------------
    Row {
        id: lights
        // Centred 26 points from the window's corner, 23 apart, as on macOS.
        x: 11; y: 11
        spacing: 9
        HoverHandler { id: lightsHover }
        // Tell KWin where the green light is, for the larger lights on touch.
        function reportLights() {
            const p = mapToItem(null, 2 * 23 + 7, 7);
            windowButtons.place(p.x, p.y);
        }
        Component.onCompleted: Qt.callLater(reportLights)
        onXChanged: reportLights()
        onYChanged: reportLights()
        Connections { target: window; function onActiveChanged() { lights.reportLights(); } }
        Repeater {
            model: [
                { color: "#ff5f57", glyph: "×", svg: windowButtons.closeSvg, action: () => window.close() },
                { color: "#febc2e", glyph: "−", svg: windowButtons.minimizeSvg, action: () => window.showMinimized() },
                { color: "#28c840", glyph: "+", svg: windowButtons.maximizeSvg, action: () => window.visibility === Window.Maximized ? window.showNormal() : window.showMaximized() },
            ]
            delegate: Rectangle {
                required property var modelData
                width: 14; height: 14; radius: 7
                color: modelData.svg ? "transparent" : window.active || lightsHover.hovered ? modelData.color : Ink.wash(0.18)
                // The window theme's own button, as KWin draws it on other windows.
                KSvg.SvgItem {
                    anchors.centerIn: parent
                    width: 16; height: 16
                    visible: !!parent.modelData.svg
                    imagePath: parent.modelData.svg
                    elementId: (lightTap.pressed ? "pressed" : lightsHover.hovered ? "hover" : window.active ? "active" : "inactive")
                               + (!window.active && (lightTap.pressed || lightsHover.hovered) ? "-inactive" : "") + "-center"
                }
                Text {
                    anchors.centerIn: parent
                    visible: lightsHover.hovered && !parent.modelData.svg
                    text: parent.modelData.glyph
                    color: Qt.rgba(0, 0, 0, 0.6)
                    font.pixelSize: 11
                    font.bold: true
                }
                required property int index
                TapHandler {
                    id: lightTap
                    onTapped: parent.modelData.action()
                    // Held, the green light opens macOS 26's tiling menu, as
                    // KWin's green button does on other windows.
                    longPressThreshold: 0.4
                    onLongPressed: if (parent.index === 2) windowButtons.hold(lights.x + parent.x + 7, lights.y + parent.y + 7)
                }
            }
        }
    }

    // ---- Places -----------------------------------------------------------------
    ListView {
        id: list
        anchors.fill: parent
        // Laid over macOS 26: first heading centred 63 points down, rows 32
        // apart, a heading 8 points above each section's first row.
        anchors.topMargin: 31  // the sidebar panel itself starts 8 points down
        anchors.leftMargin: 10
        anchors.rightMargin: 10
        clip: true
        model: entries
        boundsBehavior: Flickable.StopAtBounds
        delegate: Item {
            id: place
            required property var modelData
            required property int index
            // A section heading above the first entry of each section.
            readonly property bool firstInSection: index === 0 || sidebar.entries[index - 1].section !== modelData.section
            readonly property string name: modelData.name
            readonly property url url: modelData.url
            readonly property string iconName: modelData.iconName
            readonly property bool ejectable: modelData.ejectable
            readonly property int placeRow: modelData.row
            // Unmounted drives have no URL yet: never "current", or every one of
            // them would light up together.
            readonly property bool current: String(url) !== "" && (String(url) === String(sidebar.currentUrl)
                || (String(url) === "file:///" && String(sidebar.currentUrl) === String(host.macintoshHD())))
            width: list.width
            height: sidebar.rowHeight + (firstInSection ? 32 : 0)
            Text {
                visible: place.firstInSection
                x: 8
                y: 24 - height / 2
                text: place.modelData.section
                color: Ink.wash(0.42)
                font.pixelSize: 11
                font.weight: Font.DemiBold
            }
            Item {
                id: rowBox
                anchors.bottom: parent.bottom
                width: parent.width
                height: sidebar.rowHeight
                HoverHandler { id: rowHover }
                TapHandler { onTapped: sidebar.openPlace(place.modelData) }
                // Drives get Open, Mount and Eject on a right-click.
                TapHandler {
                    acceptedButtons: Qt.RightButton
                    enabled: place.modelData.mountable || place.ejectable
                    onTapped: (eventPoint) => {
                        driveMenu.entry = place.modelData;
                        const p = rowBox.mapToItem(sidebar, eventPoint.position.x, eventPoint.position.y);
                        driveMenu.popup(p.x, p.y);
                    }
                }
                FolderDrop { id: placeDrop; anchors.fill: parent; target: place.url; enabled: !place.modelData.localdrop }
                DropArea {
                    id: ldDrop
                    enabled: !!place.modelData.localdrop
                    anchors.fill: parent
                    keys: ["text/uri-list"]
                    onDropped: drop => { if (drop.hasUrls) { sidebar.localDropRequested(drop.urls); drop.acceptProposedAction(); } }
                }
            }
            Rectangle {
                anchors.fill: rowBox
                radius: 10
                color: placeDrop.containsDrag || ldDrop.containsDrag ? Ink.wash(0.2)
                    : place.current ? Ink.wash(0.12) : (rowHover.hovered ? Ink.wash(0.05) : "transparent")
            }
            TagDots {
                visible: !!place.modelData.tag
                x: 11
                anchors.verticalCenter: rowBox.verticalCenter
                tags: place.modelData.tag ? [place.modelData.tag] : []
                size: 11
            }
            Kirigami.Icon {
                id: placeIcon
                visible: !place.modelData.tag
                x: 8
                anchors.verticalCenter: rowBox.verticalCenter
                width: sidebar.rowIcon; height: sidebar.rowIcon
                // Outlines in the text colour; the current place's in the accent colour.
                source: place.modelData.iconSource || (place.iconName || "folder") + "-symbolic"
                fallback: place.iconName || "folder"
                isMask: true
                color: place.current ? Ink.accent : Ink.text
            }
            Text {
                anchors.left: placeIcon.right
                anchors.leftMargin: 8
                anchors.right: ejectButton.visible ? ejectButton.left : parent.right
                anchors.rightMargin: 6
                anchors.verticalCenter: rowBox.verticalCenter
                text: place.name
                elide: Text.ElideRight
                color: place.current ? Ink.accent : Ink.text
                font.pixelSize: sidebar.rowFont
            }
            Kirigami.Icon {
                id: ejectButton
                visible: place.ejectable
                anchors.right: parent.right
                anchors.rightMargin: 8
                anchors.verticalCenter: rowBox.verticalCenter
                width: 14; height: 14
                source: "media-eject-symbolic"
                isMask: true
                color: Ink.wash(0.55)
                TapHandler { onTapped: places.eject(place.placeRow) }
            }
        }
    }

    PantryMenu {
        id: driveMenu
        property var entry: null
        PantryMenuItem {
            text: qsTr("Open")
            icon.name: "document-open-symbolic"
            onTriggered: sidebar.openPlace(driveMenu.entry)
        }
        PantryMenuItem {
            visible: !!driveMenu.entry && driveMenu.entry.mountable
            text: qsTr("Mount “%1”").arg(driveMenu.entry ? driveMenu.entry.name : "")
            icon.name: "drive-harddisk-symbolic"
            onTriggered: sidebar.mountPlace(driveMenu.entry, false)
        }
        PantrySeparator { visible: !!driveMenu.entry && driveMenu.entry.ejectable }
        PantryMenuItem {
            visible: !!driveMenu.entry && driveMenu.entry.ejectable
            text: qsTr("Eject “%1”").arg(driveMenu.entry ? driveMenu.entry.name : "")
            icon.name: "media-eject-symbolic"
            onTriggered: places.eject(driveMenu.entry.row)
        }
    }

    // Why a drive couldn't be mounted (wrong password, unsupported format...).
    QQC2.Popup {
        id: mountError
        property alias text: errorText.text
        x: 10; y: sidebar.height - height - 10
        width: sidebar.width - 20
        padding: 10
        closePolicy: QQC2.Popup.CloseOnPressOutside | QQC2.Popup.CloseOnEscape
        background: Rectangle { radius: 10; color: Ink.tint(0.97); border.color: Ink.wash(0.13) }
        contentItem: Text {
            id: errorText
            wrapMode: Text.Wrap
            color: Ink.text
            font.pixelSize: 12
        }
    }
}
