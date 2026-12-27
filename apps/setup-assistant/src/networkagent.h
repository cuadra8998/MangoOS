// SPDX-License-Identifier: GPL-3.0-or-later
// MangoOS Recovery's Wi-Fi passwords: Recovery runs without Plasma, so
// nothing else answers NetworkManager when a network needs a password. This
// is NetworkManager's secret agent for Recovery's session: when a network is
// joined (from the Wi-Fi menu) and needs a password, Recovery asks for it in
// its own alert (passwordRequested), and the answer goes back to
// NetworkManager. A wrong password asks again. Passwords are kept in memory
// only, for reconnecting while Recovery runs.
//
// On an installed MangoOS (setDesktop: mangoos-wifi-agent, apps/alert) the
// same prompt stands in for Plasma's KDE password window. NetworkManager
// asks the most recently started agent first and stops if it cancels, so
// this one, started after Plasma's (in kded), is asked first. It asks only
// about Wi-Fi; anything else (VPN, mobile, wired) it passes on to Plasma's.
// Passwords stay where they are kept now: NetworkManager keeps most itself
// (and asks no one for them); one Plasma keeps in KWallet is answered by
// Plasma, and saving and deleting are passed on to it.
#pragma once

#include <QDBusContext>
#include <QDBusMessage>
#include <QDBusObjectPath>
#include <QHash>
#include <QMap>
#include <QObject>
#include <QVariantMap>

using NMVariantMapMap = QMap<QString, QVariantMap>;
Q_DECLARE_METATYPE(NMVariantMapMap)

class NetworkAgent : public QObject, protected QDBusContext
{
    Q_OBJECT
    Q_CLASSINFO("D-Bus Interface", "org.freedesktop.NetworkManager.SecretAgent")
public:
    explicit NetworkAgent(QObject *parent = nullptr);
    // Registers with NetworkManager (not in --test: the real system's
    // own agent answers there).
    void start();
    void setDesktop(bool desktop) { m_desktop = desktop; }
    // For --test and screenshots: ask as a real request would.
    Q_INVOKABLE void simulate(const QString &network, const QString &kind, bool wrong);

    // The person's answer to passwordRequested(id, …): Join (password, and
    // a user name for a work network) or Cancel.
    Q_INVOKABLE void answer(int id, const QString &password, const QString &user = {});
    Q_INVOKABLE void cancel(int id);

Q_SIGNALS:
    // network: its name; kind: "wpa", "wep" or "enterprise" (asks for a
    // user name too); wrong: the last password didn't work.
    void passwordRequested(int id, const QString &network, const QString &kind, bool wrong);
    void requestCancelled(int id);
    void logLine(const QString &level, const QString &text);

public Q_SLOTS:
    // org.freedesktop.NetworkManager.SecretAgent
    NMVariantMapMap GetSecrets(const NMVariantMapMap &connection, const QDBusObjectPath &path,
                               const QString &setting, const QStringList &hints, uint flags);
    void CancelGetSecrets(const QDBusObjectPath &path, const QString &setting);
    void SaveSecrets(const NMVariantMapMap &connection, const QDBusObjectPath &path);
    void DeleteSecrets(const NMVariantMapMap &connection, const QDBusObjectPath &path);

private Q_SLOTS:
    void stateChanged(uint state);

private:
    struct Request {
        QDBusMessage message;
        QString path;
        QString setting;
        QString kind;
        QString network;
        uint flags = 0;
    };
    NMVariantMapMap secretsFor(const Request &r, const QString &password, const QString &user) const;
    void prompt(int id);
    bool m_desktop = false;
    int m_next = 1;
    QHash<int, Request> m_requests;
    QHash<QString, NMVariantMapMap> m_saved;   // connection path → its secrets
};
