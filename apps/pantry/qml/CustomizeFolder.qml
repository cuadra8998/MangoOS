// SPDX-License-Identifier: GPL-3.0-or-later
// macOS 26's Customize Folder popover: the folder as it will look and its
// name, a row of colours (none, the tag colours, a custom colour), then a
// grid of symbols and emoji to put on the folder, with search. Every choice
// applies at once, as in macOS.
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Effects
import QtQuick.Window
import org.kde.kirigami as Kirigami

QQC2.Popup {
    id: pop
    // The folders being customised (items with url, name, iconName).
    property var items: []
    readonly property var urls: items.map(i => i.url)
    readonly property var first: items.length ? items[0] : null

    // Next to the item it was opened for (at: a point in the popup's parent).
    function openFor(list, at) {
        items = list;
        search.text = "";
        refresh();
        const p = parent;
        // As in macOS: beside the folder, reaching down most of the screen.
        height = Math.min(640, p.height - 16);
        x = at.x - width - 12 >= 8 ? at.x - width - 12 : Math.min(p.width - width - 8, at.x + 12);
        y = Math.max(8, Math.min(p.height - height - 8, at.y - 12));
        open();
    }

    // macOS 26's sizes, measured side by side with the reference video:
    // 300 points wide, an 86-point folder, 24-point colours, 40 x 42 cells.
    width: 300
    height: 560
    padding: 0
    modal: false
    focus: true
    closePolicy: QQC2.Popup.CloseOnEscape | QQC2.Popup.CloseOnPressOutside

    // The current choices, for the check marks.
    property var look: ({})
    property var tagList: []
    function refresh() {
        look = first ? folderLooks.look(first.url) : ({});
        tagList = first ? host.tags(first.url) : [];
    }
    Connections { target: folderLooks; function onChanged() { pop.refresh(); } }
    Connections { target: host; function onTagsChanged() { pop.refresh(); } }
    readonly property string currentColour: {
        for (const tag of tagList)
            if (colours.indexOf(tag) >= 0) return tag;
        return look.custom || "";
    }

    readonly property var colours: ["Red", "Orange", "Yellow", "Green", "Blue", "Purple", "Gray"]
    readonly property var colourNames: ({ Red: qsTr("Red"), Orange: qsTr("Orange"), Yellow: qsTr("Yellow"), Green: qsTr("Green"),
                                          Blue: qsTr("Blue"), Purple: qsTr("Purple"), Gray: qsTr("Gray") })
    TagDots { id: swatches; visible: false }
    property string hovered: ""

    // ---- The grid: symbols, then emoji by group (rows of six) ---------------
    readonly property int columns: 6
    readonly property var symbols: [
        "starred", "emblem-favorite", "emblem-important", "bookmarks", "flag", "tag", "pin",
        "folder-documents", "folder-pictures", "folder-music", "folder-videos", "folder-download", "folder-games",
        "folder-cloud", "folder-development", "user-home", "user-desktop", "computer", "smartphone",
        "applications-games", "games-highscores", "applications-multimedia", "applications-graphics", "draw-brush", "color-picker",
        "applications-science", "applications-education", "applications-office", "applications-internet", "globe", "compass",
        "map-flat", "camera-photo", "camera-video", "audio-headphones", "audio-speakers", "microphone-sensitivity-high",
        "emblem-music", "emblem-photos", "emblem-documents", "mail-unread", "mail-send", "calendar",
        "appointment-new", "clock", "alarm", "notifications", "help-hint", "dialog-information",
        "dialog-password", "security-high", "tools", "emblem-system", "utilities-terminal",
        "box", "food", "weather-clear", "weather-few-clouds", "weather-snow", "weather-storm",
        "temperature-normal", "battery-full", "network-wireless", "cloud-upload", "cloud-download", "face-smile",
    ]
    readonly property var groups: [qsTr("Smileys & People"), qsTr("Animals & Nature"), qsTr("Food & Drink"), qsTr("Activity"),
                                   qsTr("Travel & Places"), qsTr("Objects"), qsTr("Symbols"), qsTr("Flags")]
    property var emojis: []
    property var rows: []
    function rebuild() {
        if (!emojis.length) emojis = folderLooks.emojis();
        const q = search.text.trim().toLowerCase();
        const out = [];
        function add(title, cells) {
            if (!cells.length) return;
            if (title) out.push({ title: title });
            for (let i = 0; i < cells.length; i += pop.columns) out.push({ cells: cells.slice(i, i + pop.columns) });
        }
        const symbolCells = symbols.filter(s => !q || s.replace(/-/g, " ").indexOf(q) >= 0).map(s => ({ symbol: s }));
        if (q) {
            const hits = emojis.filter(e => e.n.indexOf(q) >= 0 || e.k.toLowerCase().indexOf(q) >= 0).map(e => ({ emoji: e.e, name: e.n }));
            add("", hits.concat(symbolCells));
        } else {
            add("", symbolCells);       // macOS: the symbols come first, untitled
            for (let g = 0; g < groups.length; ++g)
                add(groups[g], emojis.filter(e => e.c === g).map(e => ({ emoji: e.e, name: e.n })));
        }
        rows = out;
    }

    function pick(cell) {
        // Choosing what's already on the folder takes it off.
        if (cell.emoji !== undefined)
            folderLooks.setMark(urls, look.emoji === cell.emoji ? "" : cell.emoji, "");
        else
            folderLooks.setMark(urls, "", look.symbol === cell.symbol ? "" : cell.symbol);
    }

    // "+": macOS's Colors panel (shared with System Settings), every change
    // going to the folders straight away, as on macOS.
    ColorsPanel {
        id: customColour
        host: colorsHost
        // (Holding the app's name keeps Qt from adding " — Pantry".)
        title: i18n("Colors (Pantry)")
        function open() { openFor(swatches.swatches[pop.currentColour] || pop.currentColour || "#1e90ff"); }
        onPicked: color => folderLooks.setColor(pop.urls, color.toString())
    }

    // ---- Glass, as Pantry's menus: KWin's on the desktop; in a window, the
    // window under the popover blurred (taken just before it shows).
    background: Item {
        id: back
        readonly property var hostWindow: Window.window
        readonly property real radius: 16
        readonly property bool ownGlass: !!hostWindow && hostWindow.objectName !== "pantryDesktop"
        property point at: Qt.point(0, 0)
        function place() { at = mapToItem(null, 0, 0); }
        onWidthChanged: MenuGlass.moved()
        onHeightChanged: MenuGlass.moved()
        onXChanged: place()
        onYChanged: place()
        Item {
            anchors.fill: parent
            visible: back.ownGlass
            layer.enabled: visible
            layer.effect: MultiEffect {
                maskEnabled: true
                maskSource: shape
                maskThresholdMin: 0.5
                maskSpreadAtMin: 1
            }
            Rectangle { anchors.fill: parent; color: Ink.dark ? "#1d1e20" : "#ececee" }
            ShaderEffectSource {
                id: picture
                x: -back.at.x; y: -back.at.y
                width: back.hostWindow ? back.hostWindow.width : 0
                height: back.hostWindow ? back.hostWindow.height : 0
                sourceItem: back.ownGlass ? back.hostWindow.contentItem : null
                recursive: true
                live: false
                visible: false
            }
            MultiEffect {
                x: picture.x; y: picture.y
                width: picture.width; height: picture.height
                source: picture
                autoPaddingEnabled: false
                blurEnabled: true
                blur: 1
                blurMax: 64
                saturation: 0.35
            }
        }
        Item {
            id: shape
            anchors.fill: parent
            visible: false
            layer.enabled: true
            Rectangle { anchors.fill: parent; radius: back.radius; antialiasing: true }
        }
        Rectangle {
            anchors.fill: parent
            radius: back.radius
            color: Ink.dark ? Qt.rgba(0.08, 0.08, 0.09, 0.5) : Qt.rgba(0.97, 0.97, 0.98, 0.6)
            border.width: 1
            border.color: Ink.dark ? Qt.rgba(1, 1, 1, 0.22) : Qt.rgba(0, 0, 0, 0.12)
            antialiasing: true
        }
        function snapshot() { place(); picture.scheduleUpdate(); }
    }
    onAboutToShow: { rebuild(); Qt.callLater(() => background.snapshot()); }
    onOpened: { background.place(); MenuGlass.add(pop); }
    onClosed: MenuGlass.remove(pop)
    onXChanged: MenuGlass.moved()
    onYChanged: MenuGlass.moved()
    Component.onDestruction: MenuGlass.remove(pop)

    contentItem: Item {
        // The folder, as it will look, and its name.
        FileIcon {
            id: preview
            anchors.horizontalCenter: parent.horizontalCenter
            y: 22
            width: 86; height: 86
            url: pop.first ? pop.first.url : ""
            iconName: pop.first ? (pop.first.iconName || "folder") : "folder"
            mimeType: "inode/directory"
            preview: false
        }
        Text {
            id: title
            anchors.horizontalCenter: parent.horizontalCenter
            y: 112
            width: parent.width - 32
            horizontalAlignment: Text.AlignHCenter
            elide: Text.ElideMiddle
            text: pop.items.length > 1 ? qsTr("%1 Folders").arg(pop.items.length) : (pop.first ? pop.first.name : "")
            color: Ink.text
            opacity: 0.7
            font.pixelSize: 12
        }

        // No colour, the chosen colour (checked, set apart), the others, custom.
        Row {
            id: colourRow
            anchors.horizontalCenter: parent.horizontalCenter
            y: 135
            spacing: 8
            readonly property int size: 24
            // No colour: a tag struck through.
            Item {
                width: colourRow.size; height: colourRow.size
                Kirigami.Icon {
                    anchors.centerIn: parent
                    width: 16; height: 16
                    source: "tag-symbolic"
                    isMask: true
                    color: Ink.text
                    opacity: noneMouse.containsMouse ? 0.7 : 0.4
                }
                Rectangle {
                    anchors.centerIn: parent
                    width: 20; height: 1.5
                    rotation: -45
                    color: Ink.text
                    opacity: noneMouse.containsMouse ? 0.7 : 0.4
                }
                MouseArea {
                    id: noneMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    onContainsMouseChanged: pop.hovered = containsMouse ? qsTr("No Colour") : ""
                    onClicked: folderLooks.setColor(pop.urls, "")
                }
            }
            Repeater {
                // The chosen colour first, with a check and a divider after it.
                model: pop.currentColour !== "" ? [pop.currentColour, "|"].concat(pop.colours.filter(c => c !== pop.currentColour)) : pop.colours
                delegate: Item {
                    id: swatch
                    required property string modelData
                    readonly property bool divider: modelData === "|"
                    readonly property bool chosen: modelData === pop.currentColour
                    width: divider ? 1 : colourRow.size
                    height: colourRow.size
                    Rectangle {
                        visible: swatch.divider
                        anchors.centerIn: parent
                        width: 1; height: 16
                        color: Ink.wash(0.3)
                    }
                    Rectangle {
                        visible: !swatch.divider
                        anchors.fill: parent
                        radius: width / 2
                        color: swatches.swatches[swatch.modelData] || swatch.modelData
                        border.width: swatchMouse.containsMouse && !swatch.chosen ? 2 : 0
                        border.color: Qt.rgba(1, 1, 1, 0.8)
                        Text {
                            anchors.centerIn: parent
                            visible: swatch.chosen
                            text: "✓"
                            color: "white"
                            font.pixelSize: 13
                            font.bold: true
                        }
                    }
                    MouseArea {
                        id: swatchMouse
                        anchors.fill: parent
                        enabled: !swatch.divider
                        hoverEnabled: true
                        onContainsMouseChanged: pop.hovered = containsMouse ? (pop.colourNames[swatch.modelData] || qsTr("Custom")) : ""
                        onClicked: folderLooks.setColor(pop.urls, swatch.chosen ? "" : swatch.modelData)
                    }
                }
            }
            // Custom colour.
            Rectangle {
                width: colourRow.size; height: colourRow.size
                radius: width / 2
                color: plusMouse.containsMouse ? Ink.wash(0.25) : Ink.wash(0.15)
                Text { anchors.centerIn: parent; text: "+"; color: Ink.text; font.pixelSize: 16 }
                MouseArea {
                    id: plusMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    onContainsMouseChanged: pop.hovered = containsMouse ? qsTr("Custom Colour") : ""
                    onClicked: customColour.open()
                }
            }
        }
        // The name of the colour under the pointer.
        Text {
            id: colourName
            anchors.horizontalCenter: parent.horizontalCenter
            y: colourRow.y + colourRow.height + 3
            height: 14
            text: pop.hovered
            color: Ink.text
            opacity: 0.5
            font.pixelSize: 11
        }
        Rectangle {
            id: rule
            x: 0; width: parent.width; height: 1
            y: 188
            color: Ink.wash(0.12)
        }

        // Search: type a name ("nerd", "heart").
        // macOS shows no search field until you type: then it slides in.
        Rectangle {
            id: searchBox
            x: 22; width: parent.width - 44
            height: search.text !== "" ? 28 : 0
            opacity: search.text !== "" ? 1 : 0
            Behavior on height { NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }
            Behavior on opacity { NumberAnimation { duration: 160 } }
            y: rule.y + (search.text !== "" ? 9 : 0)
            radius: height / 2
            clip: true
            color: Ink.wash(0.08)
            border.width: search.activeFocus ? 2 : 0
            border.color: Qt.alpha(Kirigami.Theme.highlightColor, 0.7)
            Kirigami.Icon {
                x: 8
                anchors.verticalCenter: parent.verticalCenter
                width: 14; height: 14
                source: "search-symbolic"
                isMask: true
                color: Ink.text
                opacity: 0.55
            }
            TextInput {
                id: search
                x: 28; width: parent.width - 36
                anchors.verticalCenter: parent.verticalCenter
                color: Ink.text
                font.pixelSize: 13
                clip: true
                focus: true
                onTextChanged: pop.rebuild()
                Keys.onEscapePressed: pop.close()
                Text {
                    visible: !search.text
                    text: qsTr("Search")
                    color: Ink.text
                    opacity: 0.4
                    font.pixelSize: 13
                }
            }
        }

        ListView {
            id: grid
            // Six 40-point cells, 17 points in from the left; the scroll bar
            // in the rest.
            x: 22; width: parent.width - 22 - 8
            y: searchBox.y + searchBox.height + 2
            height: parent.height - y - 6
            clip: true
            model: pop.rows
            reuseItems: true
            QQC2.ScrollBar.vertical: QQC2.ScrollBar {}
            delegate: Item {
                id: row
                required property var modelData
                width: grid.width
                height: modelData.title !== undefined ? 26 : 42
                Text {
                    visible: row.modelData.title !== undefined
                    x: 6
                    anchors.bottom: parent.bottom
                    anchors.bottomMargin: 4
                    text: row.modelData.title || ""
                    color: Ink.text
                    opacity: 0.5
                    font.pixelSize: 11
                    font.weight: Font.DemiBold
                }
                Row {
                    visible: row.modelData.cells !== undefined
                    Repeater {
                        model: row.modelData.cells || []
                        delegate: Item {
                            id: cell
                            required property var modelData
                            readonly property bool chosen: modelData.emoji !== undefined ? pop.look.emoji === modelData.emoji
                                                                                          : pop.look.symbol === modelData.symbol
                            width: 40
                            height: 42
                            Rectangle {
                                anchors.centerIn: parent
                                width: 34; height: 34
                                radius: 8
                                color: cell.chosen ? Qt.alpha(Kirigami.Theme.highlightColor, 0.45)
                                    : cellMouse.containsMouse ? Ink.wash(0.12) : "transparent"
                            }
                            Text {
                                visible: cell.modelData.emoji !== undefined
                                anchors.centerIn: parent
                                text: cell.modelData.emoji || ""
                                font.family: "Noto Color Emoji"
                                font.pixelSize: 22
                            }
                            Kirigami.Icon {
                                visible: cell.modelData.symbol !== undefined
                                anchors.centerIn: parent
                                width: 22; height: 22
                                source: cell.modelData.symbol ? cell.modelData.symbol + "-symbolic" : ""
                                fallback: cell.modelData.symbol || ""
                                isMask: true
                                color: Ink.text
                                opacity: 0.65
                            }
                            MouseArea {
                                id: cellMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                onClicked: pop.pick(cell.modelData)
                            }
                            QQC2.ToolTip.visible: cellMouse.containsMouse && !!cell.modelData.name
                            QQC2.ToolTip.delay: 600
                            QQC2.ToolTip.text: cell.modelData.name || ""
                        }
                    }
                }
            }
        }
    }
}
