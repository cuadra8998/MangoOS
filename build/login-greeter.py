#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
"""MangoOS login screen: make Plasma Login's greeter match the lock screen.

The greeter's own screens are compiled into it, but it builds them from
Breeze's shared login components (clock, user list, the screen layout).
This makes a copy of those components for the greeter alone - with
MangoOS's clock and the macOS layout (date and large time at the top, and
the lock screen's own picture, name and password field low on the screen,
MangoLoginUser.qml) - and points the greeter at it. The lock screen keeps using the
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
shutil.copy(OURS / "login/MangoLoginUser.qml", DEST / "MangoLoginUser.qml")
for name in ("MangoClock.qml", "MangoStatus.qml", "MangoBattery.qml", "MangoCellular.qml", "MangoWifi.qml",
             "MangoPasswordField.qml"):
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
    // The picture, name and password field are MangoOS's, the lock
    // screen's own (MangoLoginUser.qml, made in mangoScreen()); Plasma
    // Login's stay underneath, unseen, and do the logging in.
    function mangoStyle() {
        const field = mangoFind(root, i => i.echoMode === TextInput.Password);
        if (!field || field === root.mangoField) return;
        root.mangoField = field;
        userListView.opacity = 0;
        // The field's column (the field, the message above it).
        let column = field;
        while (column.parent && column.parent !== root && column.parent.parent !== root)
            column = column.parent;
        column.opacity = 0;
        // Never focused: typing only ever goes into MangoOS's field. After a
        // wrong password Plasma Login focuses its own (unseen) field, and with
        // the on-screen keyboard's input method running, keys then went into
        // it and MangoOS's looked dead (2026-12-30). Logging in still goes
        // through it: MangoLoginUser.qml sets its text and sends it.
        field.enabled = false;
        // Its message line (an italic "Login Failed" over MangoOS's field):
        // MangoLoginUser.qml shows the messages macOS would, under the field.
        notificationsLabel.opacity = 0;
        if (root.mangoUser) root.mangoUser.breezeField = field;
    }
    // Plasma Login shows its own picture and name again after a wrong
    // password (and dims them while logging in): kept hidden, under MangoOS's.
    Connections {
        target: userListView
        function onOpacityChanged() { if (root.mangoField && userListView.opacity !== 0) userListView.opacity = 0; }
    }
    property Item mangoUser: null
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
        const userComp = Qt.createComponent(Qt.resolvedUrl("MangoLoginUser.qml"));
        if (userComp.status === Component.Ready) {
            root.mangoUser = userComp.createObject(top, {
                objectName: "mangoUser",
                screen: root,
                breezeField: root.mangoField,
                z: 50,
            });
            root.mangoUser.anchors.fill = top;
        } else {
            console.warn("MangoOS login: user:", userComp.errorString());
        }
        const footer = mangoFind(top, i => String(i).startsWith("Footer"));
        if (footer) footer.visible = false;
    }
}
'''
smc.write_text(text)
print("login-greeter: MangoOS login screen components in", DEST)
