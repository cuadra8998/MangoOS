// SPDX-License-Identifier: GPL-3.0-or-later
// File actions for QML: open, trash, new folder, rename, copy and paste,
// plus the user's home and special folders.
#pragma once
#include <QObject>
#include <QPointer>
class QAction;
class KJob;
#include <QFileSystemWatcher>
#include <QSettings>
#include <QStringList>
#include <QTimer>
#include <QUrl>
#include <QWindow>
#include <QVariant>

class PantryHost : public QObject
{
    Q_OBJECT
    Q_PROPERTY(QUrl home READ home CONSTANT)
    Q_PROPERTY(QUrl startUrl READ startUrl CONSTANT)
    // Copies, moves and trashing in progress, for Pantry's progress window:
    // [{id, title, detail, percent}]
    Q_PROPERTY(QVariantList operations READ operations NOTIFY operationsChanged)
    // The desktop window's clickable areas: all of it but Plasma's widgets.
    Q_PROPERTY(QVariantList desktopInputSurfaces READ desktopInputSurfaces NOTIFY desktopInputSurfacesChanged)
public:
    explicit PantryHost(const QUrl &start, QObject *parent = nullptr);
    QUrl home() const;
    QUrl startUrl() const;
    Q_INVOKABLE void open(const QUrl &url) const;
    // Drag files out of Pantry (to Pantry, the desktop or any app, Flatpaks too).
    // Returns the Qt::DropAction the target chose (0 when cancelled).
    Q_INVOKABLE int startDrag(const QStringList &urls, const QVariant &image);
    Q_INVOKABLE void openWith(const QUrl &url) const;
    Q_INVOKABLE void trash(const QList<QUrl> &urls) const;
    // The Trash's own: back where they came from, or gone for good.
    Q_INVOKABLE void putBack(const QList<QUrl> &urls) const;
    Q_INVOKABLE void deleteImmediately(const QList<QUrl> &urls) const;
    // Returns the new folder's name (e.g. "untitled folder 2").
    Q_INVOKABLE QString newFolder(const QUrl &dir, const QString &name) const;
    Q_INVOKABLE void rename(const QUrl &url, const QString &name) const;
    Q_INVOKABLE void copyToClipboard(const QList<QUrl> &urls, bool cut) const;
    Q_INVOKABLE void paste(const QUrl &dir) const;
    Q_INVOKABLE void duplicate(const QList<QUrl> &urls) const;
    Q_INVOKABLE void openTerminal(const QUrl &dir) const;
    // Pantry's drop: move within the same disk, copy to another one; copy
    // forces a copy. Dropping items onto their own folder does nothing.
    Q_INVOKABLE void drop(const QList<QUrl> &urls, const QUrl &target, bool copy) const;
    Q_INVOKABLE QUrl parentUrl(const QUrl &url) const;
    // Quick Look: the start of a local text file (up to 256 KB).
    Q_INVOKABLE QString readText(const QUrl &url) const;
    Q_INVOKABLE QString defaultAppName(const QString &mimeType) const;
    Q_INVOKABLE void undo() const;
    Q_INVOKABLE bool canUndo() const;
    Q_INVOKABLE QString undoText() const;
    Q_INVOKABLE QStringList tags(const QUrl &url) const;
    Q_INVOKABLE void toggleTag(const QList<QUrl> &urls, const QString &tag) const;
    Q_INVOKABLE QVariantList openWithApps(const QString &mimeType) const;
    Q_INVOKABLE void openWithApp(const QList<QUrl> &urls, const QString &serviceId) const;
    Q_INVOKABLE void chooseApp(const QList<QUrl> &urls) const;
    Q_INVOKABLE void compress(const QList<QUrl> &urls) const;
    Q_INVOKABLE void makeAlias(const QList<QUrl> &urls) const;
    Q_INVOKABLE void copyPaths(const QList<QUrl> &urls) const;
    Q_INVOKABLE QVariantMap info(const QUrl &url) const;
    Q_INVOKABLE void measure(const QUrl &url);
    // Pantry Settings, in mangoosrc [Pantry] (shared with the desktop items).
    Q_INVOKABLE QVariant setting(const QString &key, const QVariant &fallback) const;
    // System-wide look, set in System Settings > Appearance (mangoosrc [Appearance]).
    // Light or dark, as the system appearance is now. Apps don't reload
    // their palette while running, and Pantry always runs, so it follows
    // the appearance state file instead (see appearanceChanged).
    Q_INVOKABLE bool darkAppearance() const;
    // The accent colour chosen in System Settings > Appearance as "#rrggbb",
    // empty for Automatic (see accentChanged).
    Q_INVOKABLE QString accentColor() const;
    Q_INVOKABLE QVariant appearance(const QString &key, const QVariant &fallback) const
    {
        return m_settings.value(QStringLiteral("Appearance/") + key, fallback);
    }
    Q_INVOKABLE void setSetting(const QString &key, const QVariant &value);
    Q_INVOKABLE void newWindow(const QUrl &url) const;
    Q_INVOKABLE void emptyTrash() const;
    Q_INVOKABLE int trashLifetime() const;          // days, 0 = keep forever
    Q_INVOKABLE void setTrashLifetime(int days) const;
    Q_INVOKABLE void setDesktopFoldersFirst(bool first) const;
    Q_INVOKABLE QString standardPath(const QString &name) const;
    // KDE's file actions for the right-click menu: "plugins" (Quick Actions)
    // or "services" (Services). [{text, icon, id, submenu: [...]}]
    Q_INVOKABLE QVariantList fileActions(const QList<QUrl> &urls, const QString &source);
    Q_INVOKABLE void triggerFileAction(int id);
    // KDE's Properties dialog (permissions, ownership, checksums...), as in Dolphin.
    Q_INVOKABLE void showProperties(const QList<QUrl> &urls) const;
    // File > New Folder with Selection.
    Q_INVOKABLE void newFolderWith(const QUrl &dir, const QList<QUrl> &urls) const;
    // A folder of links to every file in your home with this tag (the file
    // indexer may not cover every folder, so Pantry looks itself).
    Q_INVOKABLE QUrl tagFolder(const QString &tag) const;
    // Pantry's sounds: MangoOS's own, or the sound theme's.
    Q_INVOKABLE void playSound(const QString &name, const QString &fallback = QString()) const;
    // The desktop belongs to Pantry: Plasma's own desktop icons go away.
    Q_INVOKABLE void hidePlasmaDesktopIcons() const;
    Q_INVOKABLE void changeWallpaper() const;
    // Plasma's desktop widgets sit under Pantry's desktop layer: leave their
    // areas of that window to them (its input region), so they can be
    // clicked, dragged and right-clicked. Kept up to date as they change.
    Q_INVOKABLE void passDesktopWidgets(QWindow *window);
    Q_INVOKABLE void editWidgets() const;
    QVariantList desktopInputSurfaces() const { return m_desktopInputSurfaces; }
    // Macintosh HD as on macOS: Applications, Library, System and Users.
    Q_INVOKABLE QUrl macintoshHD() const;
    // Small JSON documents in ~/.config/mangoos (e.g. the desktop layout).
    Q_INVOKABLE QVariant readJson(const QString &name) const;
    Q_INVOKABLE void writeJson(const QString &name, const QVariant &value) const;
    // A file's time in ms: "added", "created", "modified" or "opened".
    Q_INVOKABLE qint64 fileTime(const QUrl &url, const QString &which) const;
    QVariantList operations() const;
    Q_INVOKABLE void stopOperation(int id) const;
    // [{name, url}] from "/" (or the scheme root) down to url, for the path bar.
    Q_INVOKABLE QVariantList pathParts(const QUrl &url) const;
    Q_INVOKABLE QString itemsAvailable(const QUrl &dir, int count) const;
Q_SIGNALS:
    void desktopInputSurfacesChanged();
    void tagsChanged() const;
    void measured(const QUrl &url, qint64 bytes, qint64 items);
    void settingsChanged();
    void appearanceChanged();
    void accentChanged();
    void windowRequested(const QUrl &url);
    void operationsChanged();
private:
    QUrl m_start;
    mutable QSettings m_settings;
    QFileSystemWatcher m_watcher;
    QFileSystemWatcher m_appearanceWatcher;
    QFileSystemWatcher m_accentWatcher;
    QFileSystemWatcher m_widgetsWatcher;
    QPointer<QWindow> m_desktopWindow;
    QTimer *m_widgetsTimer = nullptr;
    QVariantList m_desktopInputSurfaces;
    void readDesktopWidgets();
    QList<QPointer<QAction>> m_fileActions;
public:
    struct Operation { int id; QPointer<KJob> job; QString verb; QString name; QString destination; int count; qint64 started; };
    void watch(KJob *job, const QString &verb, const QList<QUrl> &sources, const QUrl &destination);
private:
    QList<Operation> m_operations;
    int m_nextOperation = 1;
    QObject *m_fileActionOwner = nullptr;
};
