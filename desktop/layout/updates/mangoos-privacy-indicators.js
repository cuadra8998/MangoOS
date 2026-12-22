// MangoOS: add the privacy indicators (microphone, camera and screen
// recording) to menu bars made before they existed. Plasma runs each update
// script once per user. The pills go just before Wi-Fi (after the apps'
// status icons), the dot right after Control Center in place of the bar's
// 1 pt spacer before the clock (it is 1 pt wide), as on macOS. The tray
// stops showing KDE's own screen sharing icon, which the capsule replaces.
for (const bar of panels()) {
    const widgets = bar.widgets();
    const types = widgets.map(w => w.type);
    if (!types.includes("org.kde.mac-tahoe-liquid-kde.controlcenter"))
        continue;
    // KDE's screen sharing icon is left out: the indigo capsule stands for it.
    for (const w of widgets) {
        if (w.type !== "org.kde.plasma.systemtray") continue;
        w.currentConfigGroup = ["General"];
        const off = String(w.readConfig("disabledStatusNotifiers", "")).split(",").filter(i => i);
        if (!off.includes("xdg-desktop-portal-kde")) off.push("xdg-desktop-portal-kde");
        w.writeConfig("disabledStatusNotifiers", off.join(","));
    }
    if (types.includes("org.mangoos.privacy"))
        continue;
    const idOf = type => { const w = widgets.find(x => x.type === type); return w ? String(w.id) : ""; };
    const wifi = idOf("org.kde.mac-tahoe-liquid-kde.wifi");
    const tray = idOf("org.kde.plasma.systemtray");
    const controls = idOf("org.kde.mac-tahoe-liquid-kde.controlcenter");

    bar.currentConfigGroup = ["General"];
    let order = String(bar.readConfig("AppletOrder", "")).split(";").filter(id => id);

    // The 1 pt spacer between Control Center and the clock.
    for (const w of widgets) {
        if (w.type !== "org.kde.plasma.panelspacer") continue;
        w.currentConfigGroup = ["General"];
        if (String(w.readConfig("expanding", "true")) === "false" && Number(w.readConfig("length", 0)) === 1
                && order.indexOf(String(w.id)) > order.indexOf(controls)) {
            order = order.filter(id => id !== String(w.id));
            w.remove();
            break;
        }
    }

    const pills = bar.addWidget("org.mangoos.privacy");
    pills.currentConfigGroup = ["General"];
    pills.writeConfig("part", "pills");
    const dot = bar.addWidget("org.mangoos.privacy");
    dot.currentConfigGroup = ["General"];
    dot.writeConfig("part", "dot");

    order = order.filter(id => id !== String(pills.id) && id !== String(dot.id));
    if (wifi && order.includes(wifi)) order.splice(order.indexOf(wifi), 0, String(pills.id));
    else if (tray && order.includes(tray)) order.splice(order.indexOf(tray) + 1, 0, String(pills.id));
    else order.push(String(pills.id));
    if (order.includes(controls)) order.splice(order.indexOf(controls) + 1, 0, String(dot.id));
    else order.push(String(dot.id));
    bar.currentConfigGroup = ["General"];
    bar.writeConfig("AppletOrder", order.join(";"));
}
