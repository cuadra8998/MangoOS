// SPDX-License-Identifier: GPL-3.0-or-later
// MangoOS Setup Assistant: what the screens show and what they set.
//
// The lists come from the system (locales, regions, keyboard layouts, time
// zones with their places on the map, account pictures). Nothing is changed
// while the screens are being filled in: finish() hands every choice to
// mangoos-setup-helper, which runs as root (polkit) and makes the account,
// sets the language, keyboard and time zone, and logs the new user in.
#pragma once

#include <QObject>
#include <QVariantList>
#include <QVariantMap>

class Setup : public QObject
{
    Q_OBJECT
    Q_PROPERTY(QVariantList languages READ languages CONSTANT)
    Q_PROPERTY(QVariantList regions READ regions CONSTANT)
    Q_PROPERTY(QVariantList keyboards READ keyboards CONSTANT)
    Q_PROPERTY(QVariantList timeZones READ timeZones CONSTANT)
    Q_PROPERTY(QVariantList avatars READ avatars CONSTANT)
    Q_PROPERTY(bool testMode READ testMode CONSTANT)
    Q_PROPERTY(QString wallpaper READ wallpaper CONSTANT)
public:
    explicit Setup(bool testMode, QObject *parent = nullptr);

    QVariantList languages() const { return m_languages; }   // {code, name (in itself), english}
    QVariantList regions() const { return m_regions; }       // {code, name}
    QVariantList keyboards() const { return m_keyboards; }   // {layout, variant, name}
    QVariantList timeZones() const { return m_timeZones; }   // {id, region, city, lat, lon}
    QVariantList avatars() const { return m_avatars; }       // file URLs
    bool testMode() const { return m_test; }
    QString wallpaper() const;

    // Guesses from a language: its usual region, keyboard and time zone.
    Q_INVOKABLE QString regionFor(const QString &locale) const;
    Q_INVOKABLE QVariantMap keyboardFor(const QString &locale) const;
    Q_INVOKABLE QString timeZoneFor(const QString &region) const;
    Q_INVOKABLE QString timeZoneName(const QString &id) const;
    Q_INVOKABLE QString languageName(const QString &locale) const;
    Q_INVOKABLE QString regionName(const QString &code) const;
    // An account name from a full name, as macOS makes it (lower case, no spaces).
    Q_INVOKABLE QString accountNameFor(const QString &fullName) const;
    Q_INVOKABLE bool accountNameTaken(const QString &name) const;
    Q_INVOKABLE QString clock() const;

    // Every choice, as one map: the helper applies it and logs the user in.
    Q_INVOKABLE void finish(const QVariantMap &choices);
    // After welcome: leave setup and log in to the new account.
    Q_INVOKABLE void start();

Q_SIGNALS:
    void finished(bool ok, const QString &message);

private:
    void load();
    bool m_test;
    QVariantList m_languages, m_regions, m_keyboards, m_timeZones, m_avatars;
};
