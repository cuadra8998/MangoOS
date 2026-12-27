// SPDX-License-Identifier: GPL-3.0-or-later
#include "networkagent.h"

#include <QDBusConnection>
#include <QDBusMetaType>
#include <QDBusPendingCall>

namespace
{
const QString NM = QStringLiteral("org.freedesktop.NetworkManager");
const QString AgentPath = QStringLiteral("/org/freedesktop/NetworkManager/SecretAgent");
// NetworkManager's GetSecrets flags.
constexpr uint AllowInteraction = 0x1;
constexpr uint RequestNew = 0x2;
const QString Wifi = QStringLiteral("802-11-wireless");
const QString WifiSecurity = QStringLiteral("802-11-wireless-security");
const QString Eap = QStringLiteral("802-1x");
}

NetworkAgent::NetworkAgent(QObject *parent)
    : QObject(parent)
{
    qDBusRegisterMetaType<NMVariantMapMap>();
}

void NetworkAgent::start()
{
    auto bus = QDBusConnection::systemBus();
    if (!bus.registerObject(AgentPath, this, QDBusConnection::ExportScriptableSlots | QDBusConnection::ExportAllSlots)) {
        Q_EMIT logLine(QStringLiteral("error"), QStringLiteral("Wi-Fi: can't offer to ask for passwords (%1)").arg(bus.lastError().message()));
        return;
    }
    auto call = QDBusMessage::createMethodCall(NM, QStringLiteral("/org/freedesktop/NetworkManager/AgentManager"),
                                               QStringLiteral("org.freedesktop.NetworkManager.AgentManager"), QStringLiteral("Register"));
    call << (m_desktop ? QStringLiteral("org.mangoos.wifi") : QStringLiteral("org.mangoos.recovery"));
    const QDBusMessage reply = bus.call(call);
    if (reply.type() == QDBusMessage::ErrorMessage)
        Q_EMIT logLine(QStringLiteral("error"), QStringLiteral("Wi-Fi: NetworkManager didn't take Recovery's password prompt (%1)").arg(reply.errorMessage()));
    else
        Q_EMIT logLine(QStringLiteral("info"), QStringLiteral("Wi-Fi: Recovery asks for network passwords"));
    if (m_desktop)
        return;
    // Connecting, connected, offline: for the log.
    bus.connect(NM, QStringLiteral("/org/freedesktop/NetworkManager"), NM, QStringLiteral("StateChanged"), this, SLOT(stateChanged(uint)));
}

void NetworkAgent::stateChanged(uint state)
{
    // NetworkManager's NMState.
    const char *name = state >= 70 ? "connected" : state >= 60 ? "connected (no internet)" : state >= 50 ? "connected (local only)"
        : state >= 40 ? "connecting" : state >= 30 ? "disconnecting" : state >= 20 ? "disconnected" : state >= 10 ? "asleep" : "unknown";
    Q_EMIT logLine(QStringLiteral("info"), QStringLiteral("Network: %1").arg(QLatin1String(name)));
}

NMVariantMapMap NetworkAgent::GetSecrets(const NMVariantMapMap &connection, const QDBusObjectPath &path,
                                         const QString &setting, const QStringList &hints, uint flags)
{
    Q_UNUSED(hints);
    const QString key = path.path();
    const QString id = connection.value(QStringLiteral("connection")).value(QStringLiteral("id")).toString();
    QString network = QString::fromUtf8(connection.value(Wifi).value(QStringLiteral("ssid")).toByteArray());
    if (network.isEmpty())
        network = id;
    const bool wifi = connection.value(QStringLiteral("connection")).value(QStringLiteral("type")).toString() == Wifi;
    if (m_desktop && (!wifi || (setting != WifiSecurity && setting != Eap))) {
        // Not Wi-Fi: Plasma's agent asks (NetworkManager tries it next).
        sendErrorReply(QStringLiteral("org.freedesktop.NetworkManager.SecretAgent.NoSecrets"), QStringLiteral("Not a Wi-Fi password"));
        return {};
    }
    // A password Plasma keeps (in KWallet, "agent-owned"), not wrong: Plasma
    // answers (NetworkManager asks it next). NetworkManager keeps most
    // passwords itself, and doesn't ask for those at all.
    const uint keptBy = connection.value(setting).value(setting == Eap ? QStringLiteral("password-flags") : QStringLiteral("psk-flags")).toUInt();
    if (m_desktop && (keptBy & 0x1) && !(flags & RequestNew)) {
        sendErrorReply(QStringLiteral("org.freedesktop.NetworkManager.SecretAgent.NoSecrets"), QStringLiteral("Kept by Plasma"));
        return {};
    }
    // Asked again without a new password wanted: the one given before.
    if (!(flags & RequestNew) && m_saved.contains(key) && m_saved.value(key).contains(setting))
        return m_saved.value(key);
    if (!m_desktop && !(flags & AllowInteraction)) {
        sendErrorReply(QStringLiteral("org.freedesktop.NetworkManager.SecretAgent.NoSecrets"), QStringLiteral("No password kept"));
        return {};
    }
    QString kind;
    if (setting == Eap) {
        kind = QStringLiteral("enterprise");
    } else if (setting == WifiSecurity) {
        const QString mgmt = connection.value(WifiSecurity).value(QStringLiteral("key-mgmt")).toString();
        kind = mgmt == QLatin1String("wpa-eap") ? QStringLiteral("enterprise") : mgmt == QLatin1String("none") ? QStringLiteral("wep") : QStringLiteral("wpa");
    } else {
        sendErrorReply(QStringLiteral("org.freedesktop.NetworkManager.SecretAgent.NoSecrets"), QStringLiteral("Not a Wi-Fi password"));
        Q_EMIT logLine(QStringLiteral("info"), QStringLiteral("Network: %1 asked for %2, which Recovery doesn't ask for").arg(network, setting));
        return {};
    }
    setDelayedReply(true);
    const int n = m_next++;
    m_requests.insert(n, Request{message(), key, setting, kind, network, flags});
    prompt(n);
    return {};
}

void NetworkAgent::prompt(int id)
{
    const Request &r = m_requests[id];
    if (!(r.flags & AllowInteraction)) {
        QDBusConnection::systemBus().send(r.message.createErrorReply(
            QStringLiteral("org.freedesktop.NetworkManager.SecretAgent.NoSecrets"), QStringLiteral("No password kept")));
        m_requests.remove(id);
        return;
    }
    Q_EMIT logLine(QStringLiteral("progress"), (r.flags & RequestNew)
        ? QStringLiteral("Wi-Fi: the password for “%1” didn't work; asking again").arg(r.network)
        : QStringLiteral("Wi-Fi: “%1” needs a password").arg(r.network));
    Q_EMIT passwordRequested(id, r.network, r.kind, r.flags & RequestNew);
}

NMVariantMapMap NetworkAgent::secretsFor(const Request &r, const QString &password, const QString &user) const
{
    NMVariantMapMap secrets;
    if (r.setting == Eap) {
        QVariantMap eap{{QStringLiteral("password"), password}};
        if (!user.isEmpty())
            eap.insert(QStringLiteral("identity"), user);
        secrets.insert(Eap, eap);
    } else if (r.kind == QLatin1String("wep")) {
        secrets.insert(WifiSecurity, {{QStringLiteral("wep-key0"), password}});
    } else {
        secrets.insert(WifiSecurity, {{QStringLiteral("psk"), password}});
    }
    return secrets;
}

void NetworkAgent::answer(int id, const QString &password, const QString &user)
{
    if (!m_requests.contains(id))
        return;
    const Request r = m_requests.take(id);
    const NMVariantMapMap secrets = secretsFor(r, password, user);
    m_saved.insert(r.path, secrets);
    if (r.message.type() == QDBusMessage::MethodCallMessage)   // (simulate() has none)
        QDBusConnection::systemBus().send(r.message.createReply(QVariant::fromValue(secrets)));
    Q_EMIT logLine(QStringLiteral("progress"), QStringLiteral("Wi-Fi: joining “%1”").arg(r.network));
}

void NetworkAgent::cancel(int id)
{
    if (!m_requests.contains(id))
        return;
    const Request r = m_requests.take(id);
    if (r.message.type() == QDBusMessage::MethodCallMessage)
        QDBusConnection::systemBus().send(r.message.createErrorReply(QStringLiteral("org.freedesktop.NetworkManager.SecretAgent.UserCanceled"),
                                                                     QStringLiteral("Cancelled")));
    Q_EMIT logLine(QStringLiteral("info"), QStringLiteral("Wi-Fi: joining “%1” cancelled").arg(r.network));
}

void NetworkAgent::CancelGetSecrets(const QDBusObjectPath &path, const QString &setting)
{
    for (auto it = m_requests.begin(); it != m_requests.end();) {
        if (it->path == path.path() && it->setting == setting) {
            QDBusConnection::systemBus().send(it->message.createErrorReply(
                QStringLiteral("org.freedesktop.NetworkManager.SecretAgent.AgentCanceled"), QStringLiteral("Cancelled")));
            Q_EMIT requestCancelled(it.key());
            it = m_requests.erase(it);
        } else {
            ++it;
        }
    }
}

void NetworkAgent::SaveSecrets(const NMVariantMapMap &connection, const QDBusObjectPath &path)
{
    if (m_desktop) {
        // Plasma keeps passwords (NetworkManager passes this on to it).
        sendErrorReply(QStringLiteral("org.freedesktop.NetworkManager.SecretAgent.Failed"), QStringLiteral("Saved by Plasma's agent"));
        return;
    }
    // Kept in memory only (a live system forgets everything anyway).
    NMVariantMapMap secrets;
    for (const QString &setting : {WifiSecurity, Eap})
        if (connection.contains(setting))
            secrets.insert(setting, connection.value(setting));
    if (!secrets.isEmpty())
        m_saved.insert(path.path(), secrets);
}

void NetworkAgent::DeleteSecrets(const NMVariantMapMap &connection, const QDBusObjectPath &path)
{
    Q_UNUSED(connection);
    m_saved.remove(path.path());
    if (m_desktop)
        sendErrorReply(QStringLiteral("org.freedesktop.NetworkManager.SecretAgent.Failed"), QStringLiteral("Deleted by Plasma's agent"));
}

void NetworkAgent::simulate(const QString &network, const QString &kind, bool wrong)
{
    const int n = m_next++;
    m_requests.insert(n, Request{QDBusMessage(), QStringLiteral("/test"), kind == QLatin1String("enterprise") ? Eap : WifiSecurity, kind, network});
    Q_EMIT passwordRequested(n, network, kind, wrong);
}
