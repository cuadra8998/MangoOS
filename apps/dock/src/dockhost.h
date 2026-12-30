// SPDX-License-Identifier: GPL-3.0-or-later
// MangoOS Dock - small native helpers for the QML Dock: settings, the pinned
// apps, opening URLs and watching the Trash.
#pragma once
#include <QFileSystemWatcher>
#include <QHash>
#include <QIcon>
#include <QObject>
#include <QSettings>
#include <QStringList>
#include <QVariant>

class DockHost : public QObject
{
    Q_OBJECT
    Q_PROPERTY(bool trashFull READ trashFull NOTIFY trashChanged)
    Q_PROPERTY(QString downloadsUrl READ downloadsUrl CONSTANT)
    // Bumped when the icon theme changes (System Settings > Appearance >
    // Icons, or a light/dark switch): app icons redraw from the new theme.
    Q_PROPERTY(int iconRevision READ iconRevision NOTIFY iconThemeChanged)
public:
    explicit DockHost(QObject *parent = nullptr);
    bool trashFull() const { return m_trashFull; }
    int iconRevision() const { return m_iconRevision; }
    Q_INVOKABLE QVariant value(const QString &key, const QVariant &fallback = {}) const;
    Q_INVOKABLE void setValue(const QString &key, const QVariant &value);
    // Pinned apps: MangoOS's own list, else the Tahoe Dock's launchers.
    Q_INVOKABLE QStringList launchers() const;
    Q_INVOKABLE void setLaunchers(const QStringList &launchers);
    Q_INVOKABLE void openUrl(const QString &url) const;
    QString downloadsUrl() const;
    Q_INVOKABLE void moveToTrash(const QStringList &urls) const;
    Q_INVOKABLE void emptyTrash() const;
    // An app's own actions (its .desktop "Actions", e.g. New Private Window).
    Q_INVOKABLE QVariantList appActions(const QString &launcherUrl) const;
    Q_INVOKABLE void runAppAction(const QString &launcherUrl, int action) const;
    // Options > Open at Login: a copy of the app's .desktop in autostart.
    Q_INVOKABLE bool opensAtLogin(const QString &launcherUrl) const;
    Q_INVOKABLE void setOpensAtLogin(const QString &launcherUrl, bool enabled) const;
    Q_INVOKABLE void invokeKWinShortcut(const QString &name) const;
    Q_INVOKABLE void playSound(const QString &name) const;
    // Firefox's open windows from its session file: [{title, tabs}], where
    // title is each window's selected tab (Firefox doesn't publish this).
    Q_INVOKABLE QVariantList firefoxWindows() const;
    // A Dock stack's files: [{name, url, icon, image, kind}], sorted by
    // "name", "added", "modified", "created" or "kind".
    Q_INVOKABLE QVariantList folderEntries(const QString &url, const QString &sort, int limit = 200) const;
    Q_INVOKABLE void showInFileManager(const QString &url) const;
    Q_INVOKABLE void copyUrls(const QStringList &urls) const;
    // How much to enlarge an icon so its squircle body fills the slot, or 0
    // when it isn't a squircle (macOS 26 puts those on a grey tile).
    Q_INVOKABLE double squircleScale(const QVariant &icon);
    // Light or dark as the system is now. The Dock always runs and apps
    // don't reload their palette, so it follows the appearance state file.
    Q_INVOKABLE bool darkAppearance() const;
    // How long KWin's Genie runs (ms): its AnimationDuration (kwinrc) times
    // the global animation speed (kdeglobals), so the Dock's preview appears
    // exactly as the window lands.
    Q_INVOKABLE int genieDuration() const;
Q_SIGNALS:
    void trashChanged();
    void appearanceChanged();
    // mangoosrc changed (System Settings, or another Dock instance).
    void settingsChanged();
    void downloadsChanged();
    void iconThemeChanged();
    // Apps were installed or removed: pinned apps that arrived (Flatpaks
    // install after the first login) show up.
    void launchersChanged();
private Q_SLOTS:
    void reloadIconTheme();
private:
    void updateTrash();
    QStringList plasmaLaunchers() const;
    mutable QSettings m_settings;
    QFileSystemWatcher m_trashWatcher;
    QFileSystemWatcher m_settingsWatcher;
    QFileSystemWatcher m_downloadsWatcher;
    QFileSystemWatcher m_appearanceWatcher;
    QString m_settingsPath;
    QString m_trashDir;
    QString m_trashState;   // KIO's trashrc: [Status] Empty, for every Trash
    bool m_trashFull = false;
    int m_iconRevision = 0;
    QHash<QString, double> m_squircleCache;
};
