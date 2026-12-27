// SPDX-License-Identifier: GPL-3.0-or-later
// Recovery's alerts: MangoOS's own alert panel (MacAlert, from apps/alert,
// as Shut Down and "not responding" use), dark, with the MangoOS badge as
// its picture, placed as those place it, and opening as a MangoOS window
// does (OpenAnimation). MangoOS's alerts are windows of their own with
// KWin's glass behind; this one is inside Recovery's window, so the glass
// is drawn here: what's behind it (`backdrop`), blurred, under MacAlert's
// own tint and rim.
import QtQuick
import QtQuick.Effects
import ".."

Item {
    id: alert
    property string title
    property string text
    property var buttons: []          // [{ text, primary }]
    property string checkText         // a checkbox, if set
    property bool checked: false
    property Item backdrop            // what the glass shows, blurred
    property alias fields: panel.fields   // text fields under the text, if any
    signal chosen(int index)
    anchors.fill: parent
    visible: false
    function open() { visible = true; panel.forceActiveFocus(); opening.restart(); }
    function close() { visible = false; }

    // Nothing behind takes clicks while it's open.
    MouseArea { anchors.fill: parent; onClicked: {} }

    // The panel and its glass, together: it opens growing about its centre.
    Item {
        id: card
        width: panel.implicitWidth
        height: panel.implicitHeight
        // Top-centred, a little above the middle, as MangoOS places alerts.
        x: Math.round((alert.width - width) / 2)
        y: Math.round(alert.height * 0.28)
        OpenAnimation { id: opening; target: card }

        // The glass: the backdrop under the panel, blurred, in its shape.
        ShaderEffectSource {
            id: behind
            anchors.fill: parent
            visible: false
            sourceItem: alert.backdrop
            live: true
            sourceRect: alert.backdrop && alert.visible
                ? Qt.rect(card.mapToItem(alert.backdrop, 0, 0).x, card.mapToItem(alert.backdrop, 0, 0).y,
                          card.width, card.height)
                : Qt.rect(0, 0, 1, 1)
        }
        Rectangle {
            id: shape
            anchors.fill: parent
            radius: 26
            visible: false
            layer.enabled: true
        }
        MultiEffect {
            anchors.fill: parent
            source: behind
            blurEnabled: true
            blurMax: 48
            blur: 1
            saturation: 0.2
            maskEnabled: true
            maskSource: shape
        }

        MacAlert {
            id: panel
            anchors.fill: parent
            dark: true
            icon: ""
            title: alert.title
            message: alert.text
            checkText: alert.checkText
            checked: alert.checked
            onCheckedChanged: alert.checked = checked
            buttons: alert.buttons
            onClicked: index => alert.chosen(index)
            onDragged: (dx, dy) => {
                card.x = Math.max(0, Math.min(alert.width - card.width, card.x + dx));
                card.y = Math.max(0, Math.min(alert.height - card.height, card.y + dy));
            }
            // Return takes the default (blue) button; an alert without one,
            // such as one that erases, needs a click.
            Keys.onReturnPressed: { const i = alert.buttons.findIndex(b => b.primary); if (i >= 0) alert.chosen(i); }
            Keys.onEscapePressed: alert.chosen(alert.buttons.length - 1)
            // The picture: the MangoOS badge, where MacAlert draws its icon.
            MangoBadge {
                x: 22; y: 22
                size: 64
            }
        }
    }
}
