// SPDX-License-Identifier: GPL-3.0-or-later
// One Pantry per session, like macOS: the first one owns the desktop and
// stays running; later launches hand their request to it over D-Bus.
#pragma once
#include <QObject>
#include <QStringList>
#include <QUrl>

class PantryBus : public QObject
{
    Q_OBJECT
    Q_CLASSINFO("D-Bus Interface", "org.mangoos.Pantry")
public:
    using QObject::QObject;
public Q_SLOTS:
    Q_SCRIPTABLE void OpenWindow(const QString &url) { Q_EMIT openRequested(QUrl(url), false); }
    Q_SCRIPTABLE void ShowSettings() { Q_EMIT openRequested(QUrl(), true); }
    // Quit politely: the desktop icons fade out first.
    Q_SCRIPTABLE void Quit() { Q_EMIT quitRequested(); }
    // LocalDrop's "Allow me to be discovered by" (Control Center): off, minutes, everyone.
    Q_SCRIPTABLE void SetLocalDropMode(const QString &mode) { Q_EMIT localDropModeRequested(mode); }
Q_SIGNALS:
    void localDropModeRequested(const QString &mode);
    void openRequested(const QUrl &url, bool settings);
    void quitRequested();
};

// freedesktop's FileManager1, so "Show in folder" in any app opens Pantry.
class FileManagerBus : public QObject
{
    Q_OBJECT
    Q_CLASSINFO("D-Bus Interface", "org.freedesktop.FileManager1")
public:
    explicit FileManagerBus(PantryBus *pantry) : QObject(pantry), m_pantry(pantry) {}
public Q_SLOTS:
    Q_SCRIPTABLE void ShowFolders(const QStringList &uris, const QString &) { for (const QString &u : uris) m_pantry->OpenWindow(u); }
    Q_SCRIPTABLE void ShowItems(const QStringList &uris, const QString &)
    {
        for (const QString &u : uris)
            m_pantry->OpenWindow(QUrl(u).adjusted(QUrl::RemoveFilename | QUrl::StripTrailingSlash).toString());
    }
    Q_SCRIPTABLE void ShowItemProperties(const QStringList &uris, const QString &) { ShowItems(uris, QString()); }
private:
    PantryBus *m_pantry;
};
