#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
"""MangoOS login screen: make Plasma Login's greeter match the lock screen.

The greeter's own screens are compiled into it, but it builds them from
Breeze's shared login components (clock, user list, the screen layout).
This makes a copy of those components for the greeter alone - with
MangoOS's clock and the macOS layout (date and large time at the top, the
user low on the screen, "Enter Password" in a pill that appears as you
type) - and points the greeter at it. The lock screen keeps using the
originals (it has its own patch, lockscreen-patch.py).

Usage: login-greeter.py [OUT] [OURS]   (defaults: the image's paths)
"""
import pathlib
import re
import shutil
import sys

BREEZE = pathlib.Path("/usr/lib64/qt6/qml/org/kde/breeze/components")
OUT = pathlib.Path(sys.argv[1] if len(sys.argv) > 1 else "/usr/share/mangoos/login-qml")
OURS = pathlib.Path(sys.argv[2] if len(sys.argv) > 2 else "/usr/share/mangoos")
DEST = OUT / "org/kde/breeze/components"

if DEST.exists():
    shutil.rmtree(DEST)
DEST.mkdir(parents=True)
for f in BREEZE.iterdir():
    if f.suffix in (".qml", ".qmltypes", ".version"):
        shutil.copy(f, DEST / f.name)

# The module, from these files (no "prefer" for the compiled-in copies), with
# Breeze's own plugin for its C++ parts.
qmldir = (BREEZE / "qmldir").read_text()
qmldir = re.sub(r"^prefer .*\n", "", qmldir, flags=re.M)
(DEST / "qmldir").write_text(qmldir)
for lib in BREEZE.glob("*.so"):
    (DEST / lib.name).symlink_to(lib)

shutil.copy(OURS / "login/Clock.qml", DEST / "Clock.qml")
for name in ("MangoClock.qml", "MangoStatus.qml", "MangoBattery.qml", "MangoCellular.qml", "MangoWifi.qml"):
    shutil.copy(OURS / "lockscreen" / name, DEST / name)


def patch(path, edits):
    text = path.read_text()
    for label, old, new in edits:
        if old not in text:
            sys.exit(f"login-greeter: {path.name}: '{label}' not found")
        text = text.replace(old, new, 1)
    path.write_text(text)


smc = DEST / "SessionManagementScreen.qml"
patch(smc, [
    ("user lower", '''            bottom: parent.verticalCenter
            // We only need an extra bottom margin when text is constrained,
            // since only in this case can the username label be a multi-line
            // string that would otherwise overflow.
            bottomMargin: constrainText ? Kirigami.Units.gridUnit * 3 : 0''',
     '''            bottom: parent.verticalCenter
            // MangoOS: the user low on the screen, as on macOS.
            bottomMargin: -root.mangoDrop'''),
    ("prompts lower", '''        anchors.top: parent.verticalCenter
        anchors.topMargin: Kirigami.Units.largeSpacing''',
     '''        anchors.top: parent.verticalCenter
        anchors.topMargin: Kirigami.Units.largeSpacing + root.mangoDrop - Kirigami.Units.gridUnit * 3.2'''),
    ("buttons closer", '''            Layout.maximumHeight: Kirigami.Units.gridUnit * 10''',
     '''            // MangoOS: less room under the password, so Sleep / Restart /
            // Shut Down stay on screen below the lowered user.
            Layout.maximumHeight: Kirigami.Units.gridUnit * 6'''),
])
text = smc.read_text()
end = text.rstrip().rfind("}")
text = text[:end] + '''
    // ---- MangoOS: the macOS login look (see build/login-greeter.py) ----
    // How far the user and password sit below the middle: the picture
    // centred at ~85% of the screen, as on macOS 26's (and our lock screen).
    readonly property real mangoDrop: height * 0.43
    // No Sleep / Restart / Shut Down / Other row: macOS's login screen has none.
    Binding { target: root; property: "actionItemsVisible"; value: false }
    // A small picture and the name in semi-bold.
    Binding {
        target: userListView.currentItem
        when: !!userListView.currentItem
        property: "faceSize"
        value: Kirigami.Units.gridUnit * 3.6
    }
    function mangoStyle() {
        const item = userListView.currentItem;
        if (item)
            for (const child of item.children)
                if (child.text !== undefined && child.font !== undefined) {
                    child.font.weight = Font.DemiBold;
                    child.color = "white";
                }
        // The password field: "Enter Password" centred in it; its pill and
        // the arrow only once you start typing.
        const field = mangoFind(root, i => i.echoMode === TextInput.Password);
        if (!field || field === root.mangoField) return;
        root.mangoField = field;
        field.horizontalAlignment = TextInput.AlignHCenter;
        field.placeholderText = "";
        Qt.createQmlObject(`import QtQuick
            import org.kde.plasma.components as PlasmaComponents3
            import org.kde.kirigami as Kirigami
            PlasmaComponents3.Label {
                anchors.centerIn: parent
                visible: parent.text.length === 0
                text: i18nd("plasma_login", "Enter Password")
                color: Qt.rgba(1, 1, 1, 0.85)
                font.weight: Font.DemiBold
                font.pointSize: Kirigami.Theme.smallFont.pointSize + 1
            }`, field);
        // The "show password" eye only once there is something to show.
        const eye = field.rightActions;
        field.rightActions = Qt.binding(() => field.text.length > 0 ? eye : []);
        if (field.background)
            field.background.opacity = Qt.binding(() => field.text.length > 0 ? 1 : 0);
        for (const sibling of field.parent.children)
            if (sibling !== field && sibling.icon !== undefined && sibling.clicked !== undefined)
                sibling.opacity = Qt.binding(() => field.text.length > 0 ? 1 : 0);
    }
    function mangoFind(item, test) {
        for (const child of item.children) {
            if (test(child)) return child;
            const found = mangoFind(child, test);
            if (found) return found;
        }
        return null;
    }
    property Item mangoField: null
    Connections {
        target: userListView
        function onCurrentItemChanged() { Qt.callLater(root.mangoStyle); }
    }
    Component.onCompleted: { Qt.callLater(mangoStyle); Qt.callLater(mangoScreen); }
    // The rest of the screen, as macOS's: the keyboard layout, battery and
    // Wi-Fi at the top right (the lock screen's MangoStatus.qml), and none of
    // Plasma's bottom bar (on-screen keyboard, battery).
    function mangoScreen() {
        const win = root.Window.window;
        if (!win) return;
        const top = win.contentItem;
        // Once per screen (this screen can be made more than once).
        for (const child of top.children)
            if (child.objectName === "mangoStatus") return;
        const unit = top.height / 1500;
        const comp = Qt.createComponent(Qt.resolvedUrl("MangoStatus.qml"));
        if (comp.status === Component.Ready) {
            const s = comp.createObject(top, {
                objectName: "mangoStatus",
                unit: unit,
                height: Math.max(26, Math.round(44 * unit)),
                z: 100,
            });
            s.anchors.top = top.top;
            s.anchors.right = top.right;
            s.anchors.topMargin = Math.round(8 * unit);
            s.anchors.rightMargin = Math.round(30 * unit);
        } else {
            console.warn("MangoOS login: status:", comp.errorString());
        }
        const footer = mangoFind(top, i => String(i).startsWith("Footer"));
        if (footer) footer.visible = false;
    }
}
'''
smc.write_text(text)
print("login-greeter: MangoOS login screen components in", DEST)
