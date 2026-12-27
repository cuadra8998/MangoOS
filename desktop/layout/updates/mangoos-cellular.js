// MangoOS: add the cellular bars (org.mangoos.cellular) to menu bars made
// before they existed, just before Wi-Fi, as iOS 26's status bar. Plasma runs
// each update script once per user. The bars take no room without a modem.
for (const bar of panels()) {
    const widgets = bar.widgets();
    const types = widgets.map(w => w.type);
    if (!types.includes("org.kde.mac-tahoe-liquid-kde.controlcenter") || types.includes("org.mangoos.cellular"))
        continue;
    const wifi = widgets.find(w => w.type === "org.kde.mac-tahoe-liquid-kde.wifi");
    const cell = bar.addWidget("org.mangoos.cellular");
    bar.currentConfigGroup = ["General"];
    let order = String(bar.readConfig("AppletOrder", "")).split(";").filter(id => id && id !== String(cell.id));
    if (wifi && order.includes(String(wifi.id))) order.splice(order.indexOf(String(wifi.id)), 0, String(cell.id));
    else order.push(String(cell.id));
    bar.writeConfig("AppletOrder", order.join(";"));
}
