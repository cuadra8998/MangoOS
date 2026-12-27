// SPDX-License-Identifier: GPL-3.0-or-later
// Accessibility: four categories; each opens its features one screen at a
// time, then comes back here with a check on the card (as macOS 26).
// MangoOS's features: Orca, KWin's Zoom, Sticky Keys, the screen flash,
// the appearance and fewer animations.
import QtQuick
import QtQuick.Effects
import QtQuick.Shapes
import ".."

Item {
    id: page
    signal next
    signal back
    anchors.fill: parent

    property string category: ""     // "" shows the cards
    property int feature: 0
    property var visited: ({})
    property var settings: win.choices.accessibility

    function setting(key) { return settings[key] === true; }
    function set(key, value) {
        const next = Object.assign({}, settings);
        next[key] = value;
        win.choose("accessibility", next);
    }

    readonly property var categories: [
        { key: "vision", name: qsTr("Vision"), icon: "eye" },
        { key: "motor", name: qsTr("Motor"), icon: "hand" },
        { key: "hearing", name: qsTr("Hearing"), icon: "ear" },
        { key: "cognitive", name: qsTr("Cognitive"), icon: "head" }
    ]
    readonly property var features: ({
        vision: [
            { key: "screenReader", title: qsTr("Screen Reader"), check: qsTr("Turn on Screen Reader"), scene: readerScene,
              body: qsTr("The screen reader speaks the items on the screen and reads text aloud, so you can use your computer with the keyboard alone.") },
            { key: "zoom", title: qsTr("Zoom"), check: qsTr("Turn on Zoom"), scene: zoomScene,
              body: qsTr("Zoom makes everything on the screen larger. Hold Meta and press = or − to zoom in and out.") }
        ],
        motor: [
            { key: "stickyKeys", title: qsTr("Sticky Keys"), check: qsTr("Turn on Sticky Keys"), scene: keyboardScene,
              body: qsTr("Sticky Keys lets you press keyboard shortcuts one key at a time, instead of holding them down together.") }
        ],
        hearing: [
            { key: "visualBell", title: qsTr("Flash the Screen"), check: qsTr("Flash the screen when an alert sound occurs"), scene: flashScene,
              body: qsTr("The screen flashes when your computer plays an alert sound, so you can see alerts you might not hear.") }
        ],
        cognitive: [
            { key: "appearance", title: qsTr("Appearance"), scene: null,
              body: qsTr("Light or dark appearance changes the colour of screen content.") },
            { key: "reduceMotion", title: qsTr("Reduce Motion"), check: qsTr("Turn on Reduce Motion"), scene: motionScene,
              body: qsTr("Reduce Motion turns off window and Dock animations, and makes moving between screens simpler.") }
        ]
    })
    readonly property var current: category === "" ? null : features[category][feature]
    readonly property string categoryName: category === "" ? "" : categories.find(c => c.key === category).name

    function shot(args) {
        if (args[0] === "done") {           // back from Cognitive
            visited = { cognitive: true };
            if (args[1]) win.choose("appearance", args[1]), Theme.dark = args[1] === "dark";
            return;
        }
        open(args[0]);
        feature = Number(args[1] || 0);
        if (args[2]) win.choose("appearance", args[2]), Theme.dark = args[2] === "dark";
    }
    function open(key) { category = key; feature = 0; }
    function forward() {
        if (category === "") { page.next(); return; }
        if (feature + 1 < features[category].length) { feature++; return; }
        const v = Object.assign({}, visited); v[category] = true; visited = v;
        category = "";
    }
    function backward() {
        if (category === "") { page.back(); return; }
        if (feature > 0) feature--; else category = "";
    }

    Panel {
        id: panel
        anchors.centerIn: parent
        icon: page.category === "" ? "accessibility" : ""
        iconSize: 83
        titleGap: 37
        eyebrow: page.categoryName
        title: page.category === "" ? qsTr("Accessibility") : page.current.title
        body: page.category !== "" ? page.current.body
              : Object.keys(page.visited).length > 0
                ? qsTr("Select another category to further customise your computer, or set up later in System Settings.")
                : qsTr("Accessibility features adapt your computer to your needs. You can turn them on now to help you finish setting up, and further customise them later in System Settings. See what's available in each of the categories below.")
        primaryText: page.category === "" && Object.keys(page.visited).length === 0 ? qsTr("Not Now") : qsTr("Continue")
        onNext: page.forward()
        onBack: page.backward()

        // The cards.
        Row {
            visible: page.category === ""
            x: 87; y: panel.contentTop + 6
            spacing: 23
            Repeater {
                model: page.categories
                Item {
                    id: card
                    required property var modelData
                    width: 144; height: 143
                    RectangularShadow {
                        anchors.fill: face; radius: face.radius; blur: 10; offset.y: 1
                        color: Qt.rgba(0, 0, 0, Theme.dark ? 0.3 : 0.08)
                    }
                    Rectangle {
                        id: face
                        anchors.fill: parent
                        radius: 11
                        color: tap.pressed || hover.hovered ? (Theme.dark ? "#474747" : "#ececec") : (Theme.dark ? "#3a3a3a" : "#ffffff")
                        border.color: Theme.dark ? Qt.rgba(1, 1, 1, 0.08) : Qt.rgba(0, 0, 0, 0.07)
                    }
                    Image {
                        id: symbol
                        anchors.horizontalCenter: parent.horizontalCenter
                        y: 38
                        width: 46; height: 40
                        fillMode: Image.PreserveAspectFit
                        source: "../icons/" + card.modelData.icon + ".svg"
                        sourceSize: Qt.size(92, 80)
                        visible: !Theme.dark
                    }
                    MultiEffect {
                        visible: Theme.dark
                        anchors.fill: symbol
                        source: symbol
                        colorization: 1
                        colorizationColor: "#cfcfcf"
                    }
                    Text {
                        anchors.horizontalCenter: parent.horizontalCenter
                        y: 96
                        text: card.modelData.name
                        font.family: Theme.font
                        font.pixelSize: 15
                        font.weight: Font.DemiBold
                        color: Theme.title
                    }
                    Rectangle {
                        visible: page.visited[card.modelData.key] === true
                        x: parent.width - 30; y: 8
                        width: 20; height: 20; radius: 10
                        color: "#30b94d"
                        Shape {
                            anchors.fill: parent
                            ShapePath {
                                strokeColor: "white"; strokeWidth: 1.8; fillColor: "transparent"
                                capStyle: ShapePath.RoundCap; joinStyle: ShapePath.RoundJoin
                                startX: 5.6; startY: 10.2
                                PathLine { x: 8.8; y: 13.4 }
                                PathLine { x: 14.4; y: 6.8 }
                            }
                        }
                    }
                    HoverHandler { id: hover }
                    TapHandler { id: tap; onTapped: page.open(card.modelData.key) }
                }
            }
        }

        // A feature: its picture and its checkbox.
        Loader {
            id: picture
            visible: page.current !== null && page.current.scene !== null
            x: (parent.width - 460) / 2
            y: panel.contentTop + 12
            sourceComponent: page.current !== null ? page.current.scene : null
        }
        CheckBox {
            visible: picture.visible
            anchors.horizontalCenter: parent.horizontalCenter
            y: picture.y + 264 + 22
            text: page.current !== null && page.current.check !== undefined ? page.current.check : ""
            checked: page.current !== null && page.setting(page.current.key)
            onCheckedChanged: if (page.current !== null && checked !== page.setting(page.current.key)) page.set(page.current.key, checked)
        }

        // Appearance: Light, Dark and Auto.
        Row {
            visible: page.current !== null && page.current.key === "appearance"
            x: 91; y: 218
            spacing: 20.5
            Repeater {
                model: [
                    { key: "light", name: qsTr("Light") },
                    { key: "dark", name: qsTr("Dark") },
                    { key: "auto", name: qsTr("Auto") }
                ]
                Column {
                    id: look
                    required property var modelData
                    spacing: 15
                    Item {
                        width: 198; height: 152
                        Rectangle {
                            visible: win.choices.appearance === look.modelData.key
                            anchors.fill: parent
                            anchors.margins: -4
                            radius: 10
                            color: "transparent"
                            border.color: "#0a6ef5"
                            border.width: 4
                        }
                        Scene {
                            anchors.fill: parent
                            radius: 6
                            MiniDesktop {
                                visible: look.modelData.key !== "auto"
                                dark: look.modelData.key === "dark"
                            }
                            // Auto: light on the left, dark on the right.
                            Item {
                                visible: look.modelData.key === "auto"
                                anchors.fill: parent
                                Item {
                                    width: 99; height: parent.height; clip: true
                                    MiniDesktop { width: 198; height: 152; anchors.fill: undefined; x: -10 }
                                }
                                Item {
                                    x: 99; width: 99; height: parent.height; clip: true
                                    MiniDesktop { width: 198; height: 152; anchors.fill: undefined; x: -7; dark: true }
                                }
                                Rectangle { x: 98; width: 2; height: parent.height; color: Qt.rgba(1, 1, 1, 0.8) }
                            }
                        }
                        TapHandler {
                            onTapped: {
                                win.choose("appearance", look.modelData.key);
                                Theme.dark = look.modelData.key === "dark";
                            }
                        }
                    }
                    Text {
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: look.modelData.name
                        font.family: Theme.font
                        font.pixelSize: 13
                        color: Theme.text
                    }
                }
            }
        }
    }

    // The pictures.
    Component {
        id: readerScene
        Scene {
            MiniDesktop { width: 460; height: 353; y: -40; showWindow: false }
            // A document and its menu, the first item selected.
            Rectangle {
                x: 184; y: 28; width: 38; height: 50; radius: 3
                color: "#f4f4f4"; border.color: Qt.rgba(0, 0, 0, 0.15)
                Column {
                    x: 8; y: 12; spacing: 5
                    Repeater { model: 4; Rectangle { width: 22; height: 4; radius: 2; color: "#9a9a9a" } }
                }
            }
            Rectangle {
                x: 214; y: 53; width: 222; height: 200; radius: 10
                color: Qt.rgba(0.96, 0.96, 0.96, 0.82); border.color: Qt.rgba(1, 1, 1, 0.7)
                Column {
                    x: 6; y: 8
                    Repeater {
                        model: [qsTr("Open"), qsTr("Open With"), qsTr("Move to Bin"), qsTr("Get Info")]
                        Item {
                            required property int index
                            required property string modelData
                            width: 210; height: index === 0 ? 23 : 31
                            Rectangle { visible: parent.index === 0; anchors.fill: parent; radius: 5; color: "#1b55c4" }
                            Rectangle { visible: parent.index > 1; x: 6; width: 198; height: 1; color: Qt.rgba(0, 0, 0, 0.12) }
                            Text {
                                x: 6; anchors.verticalCenter: parent.verticalCenter
                                anchors.verticalCenterOffset: parent.index === 0 ? 0 : -2
                                text: parent.modelData; font.family: Theme.font; font.pixelSize: 13
                                color: parent.index === 0 ? "white" : "#222"
                            }
                            Text {
                                visible: parent.index === 1; x: 190; anchors.verticalCenter: parent.verticalCenter; anchors.verticalCenterOffset: -2
                                text: "›"; font.pixelSize: 17; color: "#333"
                            }
                        }
                    }
                }
            }
            // What the screen reader says.
            Rectangle {
                x: 26; y: 174; width: 346; height: 69; radius: 6
                color: Qt.rgba(0.12, 0.13, 0.13, 0.94); border.color: Qt.rgba(1, 1, 1, 0.85); border.width: 2.5
                Text { x: 12; y: 6; text: "×"; font.pixelSize: 15; color: "#9a9a9a" }
                Text { x: 30; y: 10; text: qsTr("Menu, 4 items, Open"); font.family: Theme.font; font.pixelSize: 19; color: "white" }
            }
        }
    }
    Component {
        id: zoomScene
        Scene {
            MiniDesktop { width: 460; height: 353; y: -40 }
            Rectangle {
                x: 150; y: 46; width: 170; height: 170; radius: 85; clip: true
                color: "#fbfbfb"; border.color: "white"; border.width: 4
                Row {
                    x: 40; y: 52; spacing: 10
                    Repeater {
                        model: ["#ff5f57", "#febc2e", "#28c840"]
                        Rectangle { required property string modelData; width: 22; height: 22; radius: 11; color: modelData }
                    }
                }
                Rectangle { x: 40; y: 96; width: 110; height: 18; radius: 5; color: "#e6e8e6" }
            }
        }
    }
    Component {
        id: keyboardScene
        Scene {
            Rectangle {
                anchors.centerIn: parent; width: 420; height: 150; radius: 10
                color: "#1e1e1e"
                Column {
                    anchors.centerIn: parent; spacing: 5
                    Repeater {
                        model: [13, 13, 12, 11, 7]
                        Row {
                            required property int index
                            required property int modelData
                            anchors.horizontalCenter: parent.horizontalCenter
                            spacing: 5
                            Repeater {
                                model: parent.modelData
                                Rectangle {
                                    required property int index
                                    readonly property bool modifier: parent.parent.index === 4 && index < 3
                                    width: parent.parent.index === 4 && index === 3 ? 120 : 24
                                    height: 21; radius: 4
                                    color: modifier ? "#1b55c4" : "#3a3a3a"
                                }
                            }
                        }
                    }
                }
            }
        }
    }
    Component {
        id: flashScene
        Scene {
            MiniDesktop { width: 460; height: 353; y: -40 }
            Rectangle { anchors.fill: parent; color: "white"; opacity: 0.55 }
        }
    }
    Component {
        id: motionScene
        Scene {
            MiniDesktop { width: 460; height: 353; y: -40 }
        }
    }
}
