// MangoOS: add the on-screen keyboard item (org.mangoos.keyboard) to menu
// bars made before it existed, just before Spotlight. It starts hidden:
// System Settings > Menu Bar turns it on. Plasma runs each update script
// once per user.
for (const bar of panels()) {
    const widgets = bar.widgets();
    const types = widgets.map(w => w.type);
    if (!types.includes("org.kde.mac-tahoe-liquid-kde.controlcenter") || types.includes("org.mangoos.keyboard"))
        continue;
    const next = widgets.find(w => w.type === "org.mangoos.spotlight")
        || widgets.find(w => w.type === "org.kde.mac-tahoe-liquid-kde.controlcenter");
    const key = bar.addWidget("org.mangoos.keyboard");
    bar.currentConfigGroup = ["General"];
    let order = String(bar.readConfig("AppletOrder", "")).split(";").filter(id => id && id !== String(key.id));
    if (next && order.includes(String(next.id))) order.splice(order.indexOf(String(next.id)), 0, String(key.id));
    else order.push(String(key.id));
    bar.writeConfig("AppletOrder", order.join(";"));
}
