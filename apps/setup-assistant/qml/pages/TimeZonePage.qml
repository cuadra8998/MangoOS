// SPDX-License-Identifier: GPL-3.0-or-later
// Select Your Time Zone: click the map, or pick the closest city; or let
// the time zone follow the location.
import QtQuick
import QtQuick.Controls.Basic
import ".."

Item {
    id: page
    signal next
    signal back
    anchors.fill: parent

    property string zone: win.choices.timeZone
    readonly property var current: setup.timeZones.find(z => z.id === zone) || setup.timeZones[0]
    // The map, as macOS's (tools/make-maps.py): equirectangular, 1.645 pt a
    // degree from 170.3 W (the far east wraps round) and 83 N.
    function toMap(lat, lon) {
        const x = (lon + 170.3) * 1.645;
        return Qt.point(x < 0 ? x + 360 * 1.645 : x, (83 - lat) * 1.645);
    }
    function nearest(x, y) {
        let best = null, bestD = 1e9;
        for (const z of setup.timeZones) {
            const p = toMap(z.lat, z.lon);
            const d = (p.x - x) * (p.x - x) + (p.y - y) * (p.y - y);
            if (d < bestD) { bestD = d; best = z; }
        }
        return best;
    }
    readonly property var cities: setup.timeZones.map(z => ({ id: z.id, name: z.city + " - " + setup.regionName(z.region) }))
                                                 .sort((a, b) => a.name.localeCompare(b.name))

    Panel {
        id: panel
        anchors.centerIn: parent
        title: qsTr("Select Your Time Zone")
        onBack: page.back()
        onNext: {
            win.choose("timeZone", page.zone);
            win.choose("automaticTimeZone", automatic.checked);
            page.next();
        }

        Item {
            id: map
            x: 112; y: 130
            width: 593; height: 234
            opacity: automatic.checked ? 0.5 : 1
            Image {
                anchors.fill: parent
                source: "../icons/worldmap-" + (Theme.dark ? "dark" : "light") + ".svg"
                sourceSize: Qt.size(width * 2, height * 2)
            }
            Rectangle {
                readonly property point at: page.toMap(page.current.lat, page.current.lon)
                x: at.x - width / 2; y: at.y - height / 2
                width: 11; height: 11; radius: 5.5
                color: "#2f7ff0"
                border.color: "white"; border.width: 2
            }
            TapHandler {
                enabled: !automatic.checked
                onTapped: ev => { const z = page.nearest(ev.position.x, ev.position.y); if (z) page.zone = z.id; }
            }
        }
        Text {
            x: 146; y: 373
            lineHeight: 1.1
            text: qsTr("Click your part of the world, and then choose a city by selecting below.") + "\n"
                  + qsTr("You can also have the time zone change automatically, if possible, based on your current location.")
            font.family: Theme.font
            font.pixelSize: 11
            color: Theme.body
        }

        Rectangle {
            x: 137; y: 412
            width: 544; height: 127
            radius: 10
            color: Theme.dark ? "#232323" : "#f3f3f3"
            Column {
                x: 9; width: parent.width - 18
                Item {
                    width: parent.width; height: 38
                    Text { y: 11; text: qsTr("Set time zone automatically using current location"); font.family: Theme.font; font.pixelSize: 13; color: Theme.text }
                    Toggle { id: automatic; anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter; checked: win.choices.automaticTimeZone && win.choices.location }
                }
                Rectangle { width: parent.width; height: 1; color: Theme.dark ? Qt.rgba(1, 1, 1, 0.07) : Qt.rgba(0, 0, 0, 0.07) }
                Item {
                    width: parent.width; height: 38
                    Text { anchors.verticalCenter: parent.verticalCenter; text: qsTr("Time Zone"); font.family: Theme.font; font.pixelSize: 13; color: Theme.text }
                    Text { anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter; text: setup.timeZoneName(page.zone); font.family: Theme.font; font.pixelSize: 13; color: Theme.body }
                }
                Rectangle { width: parent.width; height: 1; color: Theme.dark ? Qt.rgba(1, 1, 1, 0.07) : Qt.rgba(0, 0, 0, 0.07) }
                Item {
                    width: parent.width; height: 48
                    Text { y: 10; text: qsTr("Closest City"); font.family: Theme.font; font.pixelSize: 13; color: Theme.text }
                    ComboBox {
                        id: city
                        enabled: !automatic.checked
                        anchors.right: parent.right
                        y: 11
                        width: 244; height: 26
                        model: page.cities
                        textRole: "name"
                        valueRole: "id"
                        currentIndex: page.cities.findIndex(c => c.id === page.zone)
                        onActivated: page.zone = currentValue
                        font.family: Theme.font
                        font.pixelSize: 11
                        background: Rectangle {
                            radius: 6
                            color: Theme.dark ? "#2e2e2e" : "#ffffff"
                            border.color: Theme.dark ? Qt.rgba(1, 1, 1, 0.08) : Qt.rgba(0, 0, 0, 0.12)
                        }
                        contentItem: Text {
                            leftPadding: 8
                            verticalAlignment: Text.AlignVCenter
                            text: city.displayText
                            font: city.font
                            color: Theme.text
                            elide: Text.ElideRight
                        }
                        indicator: Rectangle {
                            x: city.width - width - 4; y: 4
                            width: 18; height: 18; radius: 4
                            color: Theme.dark ? "#3c3c3c" : "#ececec"
                            Text { anchors.centerIn: parent; text: "⌄"; font.pixelSize: 13; color: Theme.text; anchors.verticalCenterOffset: -3 }
                        }
                    }
                }
            }
        }
    }
    Keys.onReturnPressed: panel.next()
    focus: true
}
