// SPDX-License-Identifier: GPL-3.0-or-later
// Terms and Conditions: MangoOS's licences, and the software it's built on.
import QtQuick
import QtQuick.Controls.Basic
import ".."

Item {
    id: page
    signal next
    signal back
    anchors.fill: parent

    Panel {
        id: panel
        anchors.centerIn: parent
        canGoBack: false
        title: qsTr("Terms and Conditions")
        body: qsTr("Important: Use of MangoOS and the software that comes with it is subject to these terms. Please read them carefully.")
        primaryText: qsTr("Agree")
        secondaryText: qsTr("Disagree")
        secondaryBeside: true
        onNext: page.next()
        onSecondary: page.back()

        Flickable {
            id: terms
            x: panel.column - 10; y: 184
            width: 470; height: 300
            contentHeight: text.height + 8
            clip: true
            boundsBehavior: Flickable.StopAtBounds
            ScrollBar.vertical: ScrollBar { width: 8 }
            Column {
                id: text
                width: parent.width - 16
                spacing: 18
                Repeater {
                    model: [
                        { letter: "A.", title: qsTr("MangoOS Software Licence"), lines: [
                            "MANGOOS\nSOFTWARE LICENCE FOR MangoOS",
                            "For use on any computer",
                            "MANGOOS IS FREE SOFTWARE: YOU CAN REDISTRIBUTE IT AND/OR MODIFY IT UNDER THE TERMS OF THE GNU GENERAL PUBLIC LICENSE AS PUBLISHED BY THE FREE SOFTWARE FOUNDATION, EITHER VERSION 3 OF THE LICENSE, OR (AT YOUR OPTION) ANY LATER VERSION.",
                            "MANGOOS IS DISTRIBUTED IN THE HOPE THAT IT WILL BE USEFUL, BUT WITHOUT ANY WARRANTY; WITHOUT EVEN THE IMPLIED WARRANTY OF MERCHANTABILITY OR FITNESS FOR A PARTICULAR PURPOSE. SEE THE GNU GENERAL PUBLIC LICENSE FOR MORE DETAILS.",
                            "YOU SHOULD HAVE RECEIVED A COPY OF THE GNU GENERAL PUBLIC LICENSE ALONG WITH MANGOOS. IF NOT, SEE HTTPS://WWW.GNU.ORG/LICENSES/."
                        ] },
                        { letter: "B.", title: qsTr("Bazzite and Fedora Linux"), lines: [
                            "MANGOOS IS BUILT ON BAZZITE, WHICH IS BUILT ON FEDORA LINUX. EACH OF THEIR PACKAGES IS COVERED BY ITS OWN LICENCE, MOSTLY FREE AND OPEN SOURCE LICENCES SUCH AS THE GPL, LGPL, MIT AND APACHE LICENCES.",
                            "THE LICENCE OF EVERY INSTALLED PACKAGE CAN BE FOUND IN /usr/share/licenses."
                        ] },
                        { letter: "C.", title: qsTr("KDE Plasma"), lines: [
                            "THE DESKTOP IS KDE PLASMA, FREE SOFTWARE BY THE KDE COMMUNITY, COVERED BY THE GPL, LGPL AND OTHER FREE LICENCES. SEE HTTPS://KDE.ORG/COMMUNITY/WHATISKDE/LICENSING/."
                        ] }
                    ]
                    Column {
                        id: section
                        required property var modelData
                        width: text.width
                        spacing: 0
                        Row {
                            spacing: 6
                            leftPadding: 10
                            Text { text: section.modelData.letter; font.family: Theme.font; font.pixelSize: 14; font.weight: Font.Bold; color: Theme.text }
                            Column {
                                Text { text: section.modelData.title; font.family: Theme.font; font.pixelSize: 14; font.weight: Font.Bold; color: Theme.text }
                                Text { text: qsTr("ENGLISH"); font.family: Theme.font; font.pixelSize: 11; color: Theme.body }
                            }
                        }
                        Column {
                            x: 40
                            topPadding: 26
                            spacing: 26
                            width: parent.width - 40
                            Repeater {
                                model: section.modelData.lines
                                Text {
                                    required property string modelData
                                    width: parent.width
                                    wrapMode: Text.Wrap
                                    text: modelData
                                    lineHeight: 1.12
                                    font.family: Theme.font
                                    font.pixelSize: 11
                                    color: Theme.body
                                }
                            }
                        }
                    }
                }
            }
        }
        Text {
            x: panel.column; y: 486
            width: 456
            wrapMode: Text.Wrap
            lineHeight: 1.1
            text: qsTr("The licences of all of MangoOS's software are saved on your system, and can be found in About This Computer. MangoOS's own is posted at github.com/cuadra8998/MangoOS")
            font.family: Theme.font
            font.pixelSize: 11
            color: Theme.text
        }
    }
}
