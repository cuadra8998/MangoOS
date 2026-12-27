// SPDX-License-Identifier: GPL-3.0-or-later
// A small picture of the MangoOS desktop for the setup screens: the wallpaper
// with rounded corners, and whatever the screen draws on it.
import QtQuick
import QtQuick.Effects

Item {
    id: scene
    property bool darkWindows: false
    property real radius: 8
    default property alias content: inner.data
    width: 460
    height: 264

    Image {
        id: paper
        anchors.fill: parent
        source: setup.wallpaper
        sourceSize.width: 960
        fillMode: Image.PreserveAspectCrop
        visible: false
    }
    Item {
        id: inner
        anchors.fill: parent
        visible: false
        layer.enabled: true
    }
    Rectangle {
        id: mask
        anchors.fill: parent
        radius: scene.radius
        visible: false
        layer.enabled: true
    }
    Item {
        id: all
        anchors.fill: parent
        visible: false
        layer.enabled: true
        ShaderEffectSource { anchors.fill: parent; sourceItem: paper }
        ShaderEffectSource { anchors.fill: parent; sourceItem: inner }
    }
    MultiEffect {
        anchors.fill: parent
        source: all
        maskEnabled: true
        maskSource: mask
    }
}
