// SPDX-License-Identifier: GPL-3.0-or-later
// One setup screen: the 818 x 613 panel with the back button, the symbol,
// title and text in a column 179 pt in, the screen's own controls below,
// and the buttons at the bottom corners (as macOS 26's Setup Assistant).
import QtQuick
import QtQuick.Effects

Item {
    id: panel
    width: 818
    height: 613

    property string icon             // a name in icons/
    property real iconSize: 80
    property real titleGap: 29       // from the symbol's bottom to the title
    property string title
    property string body
    property string eyebrow          // a small capital line over the title (accessibility pages)
    property string primaryText: qsTr("Continue")
    property bool primaryEnabled: true
    property string secondaryText
    property bool secondaryBeside: false   // next to the primary (Disagree), not at the left
    property string busyText
    property bool busy: false
    property bool canGoBack: true
    // The column's left edge and width, and where the screen's controls start.
    readonly property real column: 179
    readonly property real columnWidth: 460
    readonly property real contentTop: (bodyText.visible ? bodyText.y + bodyText.height : titleText.y + titleText.height) + 20
    default property alias content: area.data

    signal next
    signal back
    signal secondary

    RectangularShadow {
        anchors.fill: sheet
        radius: sheet.radius
        blur: 40
        offset.y: 8
        color: Qt.rgba(0, 0, 0, 0.18)
    }
    Rectangle {
        id: sheet
        anchors.fill: parent
        radius: 28
        color: Theme.panel
        border.color: Theme.panelEdge
        border.width: 1
    }

    BackButton {
        x: 20; y: 21
        enabled: panel.canGoBack && !panel.busy
        visible: panel.canGoBack
        onClicked: panel.back()
    }

    Symbol {
        id: symbol
        visible: panel.icon !== ""
        name: panel.icon
        x: panel.column
        y: 70
        width: panel.iconSize
        height: panel.iconSize
    }
    Text {
        id: eyebrowText
        visible: panel.eyebrow !== ""
        x: panel.column
        y: symbol.visible ? symbol.y + symbol.height + 30 : 66
        text: panel.eyebrow.toUpperCase()
        font.family: Theme.font
        font.pixelSize: 12
        font.letterSpacing: -0.2
        font.weight: Font.DemiBold
        color: Theme.body
    }
    Text {
        id: titleText
        x: panel.column
        y: eyebrowText.visible ? eyebrowText.y + eyebrowText.height + 1 : (symbol.visible ? symbol.y + symbol.height + panel.titleGap : 66)
        width: panel.columnWidth
        text: panel.title
        wrapMode: Text.Wrap
        font.family: Theme.font
        font.pixelSize: Theme.titleSize
        font.letterSpacing: Theme.tracking
        font.weight: Font.Bold
        color: Theme.title
    }
    Text {
        id: bodyText
        visible: panel.body !== ""
        x: panel.column
        y: titleText.y + titleText.height
        width: panel.columnWidth
        text: panel.body
        wrapMode: Text.Wrap
        textFormat: Text.StyledText
        lineHeight: 1.06
        font.family: Theme.font
        font.pixelSize: Theme.bodySize
        font.letterSpacing: Theme.tracking
        color: Theme.body
        linkColor: Theme.accent
        onLinkActivated: link => Qt.openUrlExternally(link)
    }

    Item {
        id: area
        anchors.fill: parent
    }

    Row {
        x: 20
        anchors.verticalCenter: primary.verticalCenter
        spacing: 8
        visible: panel.busy
        Spinner { anchors.verticalCenter: parent.verticalCenter }
        Text {
            anchors.verticalCenter: parent.verticalCenter
            text: panel.busyText
            font.family: Theme.font
            font.pixelSize: 13
            color: Theme.body
        }
    }
    Pill {
        visible: panel.secondaryText !== "" && !panel.busy
        x: panel.secondaryBeside ? primary.x - width - 17 : 20
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 21
        text: panel.secondaryText
        onClicked: panel.secondary()
    }
    Pill {
        id: primary
        visible: panel.primaryText !== ""
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        anchors.rightMargin: 20
        anchors.bottomMargin: 21
        text: panel.primaryText
        enabled: panel.primaryEnabled && !panel.busy
        onClicked: panel.next()
    }
}
