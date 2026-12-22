// SPDX-License-Identifier: GPL-2.0-or-later
// MangoOS App IDs: a window belongs to its app, as on macOS.
//
// The Dock (and the window switcher, and window icons) find a window's app by
// the desktop file name the window gives. Some apps give one no launcher has
// (OpenBubbles says "java-lang-Thread"; a game started from a launcher says
// its own), so the window shows as a separate, unknown app beside the pinned
// one. When the window comes from a Flatpak, its sandbox says which app it
// is (/proc/PID/root/.flatpak-info): such a window gets that app's name, if
// the app has a launcher. Windows that already name an installed launcher
// are left alone, and so are Steam's games (each is its own app).
//
// This is an effect only to be loaded the way KWin loads its plugins; it
// draws nothing.

#include <effect/effect.h>
#include <effect/effecthandler.h>
#include <window.h>
#include <workspace.h>

#include <QFile>
#include <QSettings>
#include <QStandardPaths>

namespace KWin
{

namespace
{
// Window::setDesktopFileName is protected: the window rules' way to it.
struct DesktopFileAccess : Window {
    using Window::setDesktopFileName;
};

bool hasLauncher(const QString &name)
{
    if (name.isEmpty()) return false;
    const QString file = name + QStringLiteral(".desktop");
    if (!QStandardPaths::locate(QStandardPaths::ApplicationsLocation, file).isEmpty()) return true;
    // Flatpak's launchers, in case KWin's search path leaves them out.
    return QFile::exists(QStringLiteral("/var/lib/flatpak/exports/share/applications/") + file)
        || QFile::exists(QStandardPaths::writableLocation(QStandardPaths::GenericDataLocation)
                         + QStringLiteral("/flatpak/exports/share/applications/") + file);
}

QString flatpakApp(pid_t pid)
{
    if (pid <= 0) return {};
    QSettings info(QStringLiteral("/proc/%1/root/.flatpak-info").arg(pid), QSettings::IniFormat);
    return info.value(QStringLiteral("Application/name")).toString();
}
} // namespace

class AppIdsEffect : public Effect
{
    Q_OBJECT
public:
    AppIdsEffect()
    {
        connect(workspace(), &Workspace::windowAdded, this, &AppIdsEffect::watch);
        for (Window *w : workspace()->windows()) watch(w);
    }
    static bool supported()
    {
        return effects->waylandDisplay() != nullptr;
    }
    bool isActive() const override
    {
        return false;
    }

private:
    void watch(Window *w)
    {
        if (!w || w->isUnmanaged()) return;
        fix(w);
        // The app may name itself again later (it would undo this).
        connect(w, &Window::desktopFileNameChanged, this, [this, w] { fix(w); }, Qt::UniqueConnection);
    }
    void fix(Window *w)
    {
        if (hasLauncher(w->desktopFileName())) return;
        const QString app = flatpakApp(w->pid());
        if (app.isEmpty() || app == QLatin1String("com.valvesoftware.Steam") || !hasLauncher(app)) return;
        if (w->desktopFileName() == app) return;
        void (Window::*set)(const QString &) = &DesktopFileAccess::setDesktopFileName;
        (w->*set)(app);
    }
};

KWIN_EFFECT_FACTORY_SUPPORTED(AppIdsEffect, "metadata.json", return AppIdsEffect::supported();)

} // namespace KWin

#include "appids.moc"
