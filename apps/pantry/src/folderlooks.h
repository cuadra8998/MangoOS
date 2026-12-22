// SPDX-License-Identifier: GPL-3.0-or-later
// macOS 26's Customize Folder: a folder's colour and the emoji or symbol on
// its face. The colour is a colour tag (as in macOS, where a tagged folder
// takes the tag's colour) or a custom colour; the emoji or symbol and the
// custom colour are kept on the folder itself (extended attribute
// "user.mangoos.folder"), so they follow it when it is moved or renamed.
#pragma once
#include <QJSValue>
#include <QObject>
#include <QUrl>
#include <QVariant>

class PantryHost;

class FolderLooks : public QObject
{
    Q_OBJECT
public:
    explicit FolderLooks(PantryHost *host, QObject *parent = nullptr);
    // {custom: "#rrggbb" or "", emoji: "🤓" or "", symbol: icon name or ""}
    Q_INVOKABLE QVariantMap look(const QUrl &url) const;
    // A colour tag's name ("Yellow"), a custom colour ("#rrggbb") or "" for none.
    Q_INVOKABLE void setColor(const QList<QUrl> &urls, const QString &color);
    // An emoji or a symbol (an icon name); both empty takes it off.
    Q_INVOKABLE void setMark(const QList<QUrl> &urls, const QString &emoji, const QString &symbol);
    // Every emoji Plasma's emoji picker knows, in the system language:
    // [{e: "🤓", n: "nerd face", k: "brainy clever …", c: category index}]
    Q_INVOKABLE QVariantList emojis() const;
Q_SIGNALS:
    void changed();
private:
    PantryHost *m_host;
    mutable QVariantList m_emojis;
};

// What the macOS Colors panel (System Settings' ColorsPanel.qml, shared with
// Pantry) asks of its host: its settings (the picker shown, the saved
// swatches) and running the eyedropper.
class ColorsHost : public QObject
{
    Q_OBJECT
public:
    using QObject::QObject;
    Q_INVOKABLE QString readConfig(const QString &file, const QString &group, const QString &key,
                                   const QString &fallback = QString()) const;
    Q_INVOKABLE void writeConfig(const QString &file, const QString &group, const QString &key,
                                 const QString &value) const;
    Q_INVOKABLE void runAsync(const QString &program, const QStringList &args, const QJSValue &callback,
                              int timeoutMs = 120000);
};
