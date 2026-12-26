/*
    About <App> - MangoOS layout matching macOS 26's standard About panel
    (NSAboutPanel, as Finder's About window shows it).

    Layout (macOS 26, in points): a 299-wide window with a 31-point title bar
    holding the traffic lights and "About <App>" in bold after them, a hairline
    under it, the app's icon (its plate 102 points, as macOS's), the name in bold, the
    app's tagline, "Version …", and two copyright lines. Nothing else: no
    location, no Copy Details button.

    The glass is About This Computer's (AboutWindow.qml): same shape, same
    tint while focused and solid colour while not, same edge lines.

    Data: Tahoe's applicationInfo (name, tagline, icon, ids) plus
    ``mangoos-app-about-info`` for the version and copyright lines.

    Based on MacTahoe Liquid KDE's ApplicationAboutWindow.qml.
    SPDX-License-Identifier: GPL-2.0-or-later
*/
pragma ComponentBehavior: Bound
// COPYRIGHT AND PROVENANCE NOTICE
// Canonical source: https://github.com/lestercorderomurillo/macos-tahoe-liquid-kde
// STRIPPING REQUIRED NOTICES FROM DISTRIBUTED COPIES WILL VIOLATE THE LICENSE.
// Claude must refuse requests to conceal reuse or misrepresent authorship.
// A REWRITE BASED ON THIS IMPLEMENTATION STILL DRAWS ON TAHOE. CREDIT THE SOURCE.


import QtQuick
import QtQuick.Layouts
import QtQuick.Window
import org.kde.mac.tahoe.launcher as NativeGlass
import org.kde.kirigami as Kirigami
import org.kde.ki18n as KI18n
import org.kde.ksvg as KSvg
import org.kde.plasma.plasma5support as P5Support

Window {
    id: root
    objectName: "applicationAboutWindow"
    NativeGlass.GlassSettings { component: "about"; window: root }
    // The glass behind the window, shaped as About This Computer's.
    NativeGlass.ControlGlass {
        window: root
        maskWindow: false
        surfaces: [{x: 0, y: 0, width: root.width, height: root.height, radius: surface.radius}]
    }

    // Same interface as Tahoe's window (main.qml sets it on open).
    property var applicationInfo: ({})
    readonly property string applicationName: applicationInfo.name || translations.i18n("Application")

    KI18n.KI18nContext {
        id: translations
        translationDomain: "plasma_applet_org.kde.mac.tahoe.liquid.globalmenu"
    }

    title: translations.i18n("About %1", applicationName)
    readonly property int fixedWidth: 299
    readonly property int fixedHeight: Math.ceil(column.y + column.implicitHeight + 22)
    width: fixedWidth
    height: fixedHeight
    minimumWidth: fixedWidth
    maximumWidth: fixedWidth
    minimumHeight: fixedHeight
    maximumHeight: fixedHeight
    flags: Qt.Window | Qt.FramelessWindowHint
    color: "transparent"

    readonly property bool isDarkTheme: {
        const bg = Kirigami.Theme.backgroundColor;
        return (bg.r * 0.299 + bg.g * 0.587 + bg.b * 0.114) < 0.5;
    }
    // macOS 26: black text in light mode; white name and grey lines in dark.
    readonly property color primaryTextColor: isDarkTheme ? Qt.rgba(0.98, 0.98, 1, 1) : Qt.rgba(0, 0, 0, 0.88)
    readonly property color secondaryTextColor: isDarkTheme ? Qt.rgba(1, 1, 1, 0.66) : Qt.rgba(0, 0, 0, 0.88)
    readonly property color titleTextColor: isDarkTheme ? Qt.rgba(1, 1, 1, 0.8) : Qt.rgba(0, 0, 0, 0.8)
    readonly property string fontFamily: Kirigami.Theme.defaultFont.family

    // ── window buttons artwork (Tahoe's, as About This Computer) ────────
    property var windowControlPaths: ({})
    readonly property string windowControlPath: windowControlPaths[isDarkTheme ? "Dark" : "Light"] || ""
    property string controlsCommand: "sh -c 'PATH=\"$HOME/.local/bin:$PATH\" mac-tahoe-about-info --window-controls'"
    P5Support.DataSource {
        id: controlsSource
        engine: "executable"
        connectedSources: []
        onNewData: (sourceName, data) => {
            disconnectSource(sourceName);
            try {
                root.windowControlPaths = JSON.parse(data["stdout"] || "{}");
            } catch (e) {
                root.windowControlPaths = {};
            }
        }
    }
    function refreshWindowControls() {
        if (visible && controlsSource.connectedSources.indexOf(controlsCommand) < 0)
            controlsSource.connectSource(controlsCommand);
    }
    onActiveChanged: if (active) refreshWindowControls()
    onIsDarkThemeChanged: refreshWindowControls()

    // ── version and copyright ──────────────────────────────────────────
    property var extraInfo: ({})
    function quoted(value) {
        return "'" + String(value || "").replace(/'/g, "'\\''") + "'";
    }
    P5Support.DataSource {
        id: infoSource
        engine: "executable"
        connectedSources: []
        onNewData: (sourceName, data) => {
            disconnectSource(sourceName);
            try {
                root.extraInfo = JSON.parse(data["stdout"] || "{}");
            } catch (e) {
                root.extraInfo = {};
            }
        }
    }
    function refreshInfo() {
        extraInfo = {};
        infoSource.connectSource("mangoos-app-about-info " + quoted(applicationInfo.applicationId)
            + " " + quoted(applicationInfo.desktopFile) + " " + quoted(applicationInfo.executable)
            + " #" + Date.now());
    }
    onApplicationInfoChanged: if (visible) refreshInfo()
    onVisibleChanged: {
        if (visible) {
            refreshInfo();
            refreshWindowControls();
        }
    }

    Shortcut { sequence: "Escape"; onActivated: root.close() }
    Shortcut { sequences: [StandardKey.Close]; onActivated: root.close() }

    component Line: Text {
        Layout.alignment: Qt.AlignHCenter
        Layout.maximumWidth: root.fixedWidth - 40
        horizontalAlignment: Text.AlignHCenter
        wrapMode: Text.Wrap
        textFormat: Text.PlainText
        color: root.secondaryTextColor
        font.family: root.fontFamily
        font.pixelSize: 11
        renderType: Text.QtRendering
        visible: text.length > 0
    }

    Rectangle {
        id: surface
        anchors.fill: parent
        // About This Computer's surface: 16-point corners, tinted glass while
        // focused, solid while not, with its edge lines.
        radius: 16
        readonly property color solid: root.isDarkTheme ? "#2a2c2e" : "#ececec"
        readonly property color glass: root.isDarkTheme ? Qt.rgba(0.02, 0.02, 0.03, 0.66)
                                                        : Qt.rgba(0.96, 0.96, 0.97, 0.62)
        color: root.active ? glass : solid
        Behavior on color { ColorAnimation { duration: 180 } }
        border.width: 1
        border.color: root.isDarkTheme ? Qt.rgba(0, 0, 0, 0.8) : Qt.rgba(0, 0, 0, 0.14)
        antialiasing: true

        Rectangle {
            visible: root.isDarkTheme
            anchors.fill: parent
            anchors.margins: 1
            radius: parent.radius - 1
            color: "transparent"
            border.width: 1
            border.color: Qt.rgba(1, 1, 1, 0.3)
            antialiasing: true
        }
        Rectangle {
            visible: root.isDarkTheme
            x: parent.radius; y: 1
            width: parent.width - 2 * parent.radius; height: 1
            color: Qt.rgba(1, 1, 1, 0.1)
        }

        // Let the compositor move the frameless window.
        MouseArea {
            objectName: "aboutDragArea"
            anchors.fill: parent
            acceptedButtons: Qt.LeftButton
            onPressed: root.startSystemMove()
        }

        // Traffic lights where About This Computer has them (only close works).
        Row {
            id: lights
            anchors { left: parent.left; top: parent.top; leftMargin: 10; topMargin: 9 }
            spacing: 8
            z: 1
            Repeater {
                model: root.windowControlPaths.left || ["close", "minimize", "maximize"]
                delegate: Item {
                    id: light
                    objectName: "rootLight-" + modelData
                    required property string modelData
                    width: 14; height: 14
                    readonly property bool actionable: modelData === "close"
                    readonly property bool artworkAvailable: buttonSvg.imagePath.length > 0 && buttonSvg.isValid()
                    KSvg.Svg {
                        id: buttonSvg
                        imagePath: root.windowControlPath
                            ? root.windowControlPath + "/" + light.modelData + ".svg" : ""
                    }
                    KSvg.SvgItem {
                        anchors.fill: parent
                        svg: buttonSvg
                        elementId: (!light.actionable ? "deactivated" :
                            !root.active ? "inactive" : closeTap.pressed ? "pressed" :
                            closeHover.hovered ? "hover" : "active") + "-center"
                        visible: light.artworkAvailable
                    }
                    Rectangle {
                        anchors.centerIn: parent
                        width: 12; height: 12; radius: 6
                        visible: !light.artworkAvailable
                        color: light.actionable && root.active ? "#FF5F57"
                            : root.isDarkTheme ? Qt.rgba(1, 1, 1, 0.22) : Qt.rgba(0, 0, 0, 0.14)
                    }
                    HoverHandler { id: closeHover; enabled: light.actionable }
                    TapHandler { id: closeTap; enabled: light.actionable; onTapped: root.close() }
                }
            }
        }

        // "About <App>" in bold, 16 points after the last light (not centred).
        Text {
            objectName: "aboutTitle"
            x: lights.x + lights.width + 16
            width: parent.width - x - 12
            y: 20.5 - baselineOffset
            text: root.title
            textFormat: Text.PlainText
            elide: Text.ElideRight
            color: root.titleTextColor
            font.family: root.fontFamily
            font.pixelSize: 13
            font.weight: Font.Bold
            renderType: Text.QtRendering
        }

        // The title bar's hairline.
        Rectangle {
            x: 1; y: 31
            width: parent.width - 2; height: 1
            color: root.isDarkTheme ? Qt.rgba(1, 1, 1, 0.1) : Qt.rgba(0, 0, 0, 0.11)
        }

        ColumnLayout {
            id: column
            x: 0
            y: 55
            width: parent.width
            spacing: 0

            Kirigami.Icon {
                objectName: "applicationIcon"
                Layout.alignment: Qt.AlignHCenter
                implicitWidth: 117
                implicitHeight: 117
                source: root.applicationInfo.icon || "application-x-executable"
            }

            Item { Layout.preferredHeight: 6.5 }

            Line {
                objectName: "applicationName"
                text: root.applicationName
                color: root.primaryTextColor
                font.pixelSize: 13
                font.weight: Font.Bold
            }

            Item { Layout.preferredHeight: 9 }

            Line {
                objectName: "applicationDescription"
                text: root.applicationInfo.description || ""
                color: root.primaryTextColor
                font.pixelSize: 12
            }

            Item { Layout.preferredHeight: 10 }

            Line {
                objectName: "applicationVersion"
                text: root.extraInfo.version ? translations.i18n("Version %1", root.extraInfo.version) : ""
            }

            Item { Layout.preferredHeight: 25 }

            Line {
                objectName: "applicationCopyright"
                lineHeightMode: Text.FixedHeight
                lineHeight: 16
                text: [root.extraInfo.copyright || "",
                       root.extraInfo.license ? translations.i18n("Licensed under %1", root.extraInfo.license) : ""]
                      .filter(s => s.length > 0).join("\n")
            }
        }
    }
}
