// SPDX-License-Identifier: GPL-3.0-or-later
// MangoOS System Settings: loads KDE settings pages (KCMs) for the QML UI.
#pragma once

#include <QHash>
#include <QJSValue>
#include <QObject>
#include <QProcess>
#include <QPointer>
#include <QVariantMap>
#include <memory>

class QQmlEngine;
class KQuickConfigModule;

class ModuleHost : public QObject
{
    Q_OBJECT
public:
    explicit ModuleHost(std::shared_ptr<QQmlEngine> engine, QObject *parent = nullptr);

    // Load a QML settings page by plugin id (e.g. "kcm_bluetooth").
    // Returns the KQuickConfigModule, or null if it is not a QML page.
    Q_INVOKABLE QObject *load(const QString &pluginId);
    // Error text from the last failed load().
    Q_INVOKABLE QString lastError() const { return m_lastError; }
    // True if the id exists as a classic (QWidget) page.
    Q_INVOKABLE bool isWidgetModule(const QString &pluginId) const;
    // The page's own name ("Night Light") for pages opened by plugin id.
    Q_INVOKABLE QString moduleName(const QString &pluginId) const;
    // Open a page in its own window (kcmshell6).
    Q_INVOKABLE void openExternal(const QString &pluginId) const;
    // Run a program and parse its JSON output (used for About data).
    Q_INVOKABLE QVariantMap runJson(const QString &program, const QStringList &args = {}) const;
    // Run a program and return its trimmed stdout.
    Q_INVOKABLE QString runText(const QString &program, const QStringList &args = {}) const;
    // Start a program without waiting.
    Q_INVOKABLE void launch(const QString &program, const QStringList &args = {}) const;
    // Run without blocking the window; callback(exitCode, stdout, stderr).
    // A run that never finishes is stopped after timeoutMs (0: never).
    Q_INVOKABLE void runAsync(const QString &program, const QStringList &args, const QJSValue &callback, int timeoutMs = 120000);
    // Run and hand each line of its output to onLine(line) as it comes, then
    // onDone(exitCode). Returns an id for stopRun().
    Q_INVOKABLE int runLines(const QString &program, const QStringList &args, const QJSValue &onLine, const QJSValue &onDone);
    Q_INVOKABLE void stopRun(int id);

    // ── Plasma, KConfig and KWin (used by MangoOS's own pages) ──
    // Run a Plasma shell script (panels(), widgets, ...) and return what it print()s.
    Q_INVOKABLE QString plasmaScript(const QString &script) const;
    // Read/write a KDE config file; nested groups are separated with "/".
    Q_INVOKABLE QString readConfig(const QString &file, const QString &group, const QString &key,
                                   const QString &fallback = {}) const;
    Q_INVOKABLE void writeConfig(const QString &file, const QString &group, const QString &key,
                                 const QString &value) const;
    Q_INVOKABLE void deleteConfig(const QString &file, const QString &group, const QString &key) const;
    // Ask KWin to re-read its settings / switch effects live.
    Q_INVOKABLE void kwinReconfigure() const;
    Q_INVOKABLE bool kwinEffectLoaded(const QString &effect) const;
    Q_INVOKABLE void kwinLoadEffect(const QString &effect) const;
    Q_INVOKABLE void kwinUnloadEffect(const QString &effect) const;
    Q_INVOKABLE bool fileExists(const QString &path) const;
    // Wallpapers to pick from, grouped as the Wallpaper page shows them:
    // [{group, name, url, thumb, dark}]. url is what Plasma's image
    // wallpaper takes (a package folder or an image file).
    Q_INVOKABLE QVariantList wallpapers() const;
    // Users & Groups. People with accounts (AccountsService, no system
    // accounts): uid, userName, realName, admin, icon, current.
    // Mice and trackpads as KWin sees them: every property of each pointer
    // device (name, touchpad, naturalScroll, pointerAcceleration...) plus its path.
    Q_INVOKABLE QVariantList inputDevices() const;
    // Change one device setting live; KWin keeps it (kcminputrc) itself.
    Q_INVOKABLE void setInputDevice(const QString &path, const QString &property, const QVariant &value) const;
    Q_INVOKABLE QVariantList users() const;
    // Groups people made (gid >= 1000, not a person's own group): name, gid, members.
    Q_INVOKABLE QVariantList groups() const;
    // A SHA-512 crypt hash for AccountsService's SetPassword.
    Q_INVOKABLE QString hashPassword(const QString &password) const;
    // Call AccountsService (path "" = the manager), letting polkit ask for
    // the password. callback(ok, errorText, result).
    Q_INVOKABLE void accounts(const QString &path, const QString &method, const QVariantList &args, const QJSValue &callback);
    // An app's name and icon from its desktop entry id ("org.kde.konsole").
    Q_INVOKABLE QVariantMap appInfo(const QString &desktopId) const;
    // Minutes the computer was awake (on and not asleep) in each of the last
    // `bins` periods of `binSeconds`, oldest first, from the system journal.
    Q_INVOKABLE QVariantList awakeMinutes(int bins, int binSeconds) const;

private:
    std::shared_ptr<QQmlEngine> m_engine;
    QHash<QString, QPointer<KQuickConfigModule>> m_modules;
    QString m_lastError;
    QHash<int, QPointer<QProcess>> m_runs;
    int m_nextRun = 1;
};
