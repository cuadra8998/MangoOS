// SPDX-License-Identifier: GPL-3.0-or-later
// Improve KDE Plasma, in place of Improve Siri & Dictation: KDE's anonymous
// usage statistics (KUserFeedback), off unless chosen.
import QtQuick
import ".."

Item {
    id: page
    signal next
    signal back
    anchors.fill: parent

    property int choice: -1          // 0 share, 1 not now

    Panel {
        id: panel
        anchors.centerIn: parent
        title: qsTr("Improve KDE Plasma")
        body: qsTr("Help KDE improve Plasma by sending anonymous statistics about how you use your computer, such as which features you use and how often. You can change this later in System Settings.")
              + "<br><br>" + qsTr("This data is not associated with you or your accounts, and contains no personal information.")
        primaryEnabled: page.choice >= 0
        onBack: page.back()
        onNext: { win.choose("feedback", page.choice === 0); page.next(); }

        Column {
            x: panel.column
            y: panel.contentTop + 21
            spacing: 7
            Radio { text: qsTr("Share Usage Statistics"); checked: page.choice === 0; onClicked: page.choice = 0 }
            Radio { text: qsTr("Not Now"); checked: page.choice === 1; onClicked: page.choice = 1 }
        }
        Text {
            x: panel.column
            anchors.bottom: parent.bottom
            anchors.bottomMargin: 71
            width: 460
            wrapMode: Text.Wrap
            textFormat: Text.StyledText
            lineHeight: 1.1
            text: qsTr("KDE's feedback lets the KDE community see which features are used, so they can decide what to work on. Statistics are sent at most once a week and are stored by KDE.")
                  + " <a href=\"https://kde.org/privacypolicy-apps/\">" + qsTr("About KDE Feedback & Privacy…") + "</a>"
            font.family: Theme.font
            font.pixelSize: 11
            color: Theme.body
            linkColor: Theme.dark ? "#3b8cf5" : "#0a6ef5"
            onLinkActivated: link => Qt.openUrlExternally(link)
        }
    }
    Keys.onReturnPressed: if (page.choice >= 0) panel.next()
    focus: true
}
