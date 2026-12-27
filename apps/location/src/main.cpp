// SPDX-License-Identifier: GPL-3.0-or-later
// MangoOS Location Services: GeoClue's agent, as macOS asks before an app
// uses the computer's location.
//
// GeoClue (the system's location service) asks its agent whether an app may
// use the location (org.freedesktop.GeoClue2.Agent.AuthorizeApp). The first
// time an app asks, this shows macOS 26's alert: "“App” would like to use
// your current location." with Don't Allow and Allow (Apple's Mac User
// Guide, "Allow apps to detect the location of your Mac"). The answer is
// kept in ~/.config/mangoos/location.ini ([Apps] desktop-id=true|false),
// where it can be changed; [General] Enabled=false turns Location Services
// off for every app.
//
// GeoClue answers by itself while no agent is registered (at login, before
// this has started), so MangoOS's own widgets ask here first, on the session
// bus (org.mangoos.LocationAgent Request), and only then turn to GeoClue.
#include <QDBusConnection>
#include <QDBusContext>
#include <QDBusMessage>
#include <QDBusServiceWatcher>
#include <QGuiApplication>
#include <QQmlApplicationEngine>
#include <QQmlContext>
#include <QQueue>
#include <QSettings>
#include <QStandardPaths>
#include <QTimer>
#include <KService>

namespace
{
const QString kService = QStringLiteral("org.freedesktop.GeoClue2");
const QString kAgentId = QStringLiteral("org.mangoos.LocationAgent");
constexpr uint kExact = 8;  // GClueAccuracyLevel EXACT

QSettings &store()
{
    static QSettings settings(QStandardPaths::writableLocation(QStandardPaths::GenericConfigLocation)
                                  + QStringLiteral("/mangoos/location.ini"),
                              QSettings::IniFormat);
    return settings;
}

struct AppInfo {
    QString name;
    QString icon;
};

// The name and icon the person knows the app by.
AppInfo appInfo(const QString &desktopId)
{
    // Plasma itself asks for the desktop's Weather widgets.
    if (desktopId == QLatin1String("org.kde.plasmashell"))
        return {QGuiApplication::translate("Location", "Weather"), QStringLiteral("gnome-weather")};
    if (const KService::Ptr service = KService::serviceByDesktopName(desktopId))
        return {service->name(), service->icon()};
    return {desktopId, QStringLiteral("application-x-executable")};
}
}

class Agent;

// The session bus side: org.mangoos.LocationAgent.Request(desktop-id) -> allowed.
class Gate : public QObject, protected QDBusContext
{
    Q_OBJECT
    Q_CLASSINFO("D-Bus Interface", "org.mangoos.LocationAgent")
public:
    explicit Gate(Agent *agent) : m_agent(agent) {}
public Q_SLOTS:
    Q_SCRIPTABLE bool Request(const QString &desktopId);
private:
    Agent *m_agent;
};

class Agent : public QObject, protected QDBusContext
{
    Q_OBJECT
    Q_CLASSINFO("D-Bus Interface", "org.freedesktop.GeoClue2.Agent")
    Q_PROPERTY(uint MaxAccuracyLevel READ maxAccuracyLevel)
    // For the alert (QML).
    Q_PROPERTY(QString appName READ appName NOTIFY askingChanged)
    Q_PROPERTY(QString appIcon READ appIcon NOTIFY askingChanged)
    Q_PROPERTY(bool asking READ asking NOTIFY askingChanged)

public:
    uint maxAccuracyLevel() const
    {
        return store().value(QStringLiteral("General/Enabled"), true).toBool() ? kExact : 0;
    }
    QString appName() const { return m_current.info.name; }
    QString appIcon() const { return m_current.info.icon; }
    bool asking() const { return m_asking; }

public Q_SLOTS:
    // GeoClue: may this app use the location, and how precisely?
    Q_SCRIPTABLE bool AuthorizeApp(const QString &desktopId, uint requested, uint &allowed)
    {
        allowed = 0;
        if (!store().value(QStringLiteral("General/Enabled"), true).toBool())
            return false;
        const QString key = QStringLiteral("Apps/") + desktopId;
        if (store().contains(key)) {
            const bool ok = store().value(key).toBool();
            allowed = ok ? requested : 0;
            return ok;
        }
        // Ask, and answer GeoClue once the person has.
        setDelayedReply(true);
        enqueue({desktopId, requested, message(), appInfo(desktopId), false});
        return false;
    }

public:
    // From Gate: true/false if already answered, else queues the call.
    int known(const QString &desktopId) const
    {
        if (!store().value(QStringLiteral("General/Enabled"), true).toBool())
            return 0;
        const QString key = QStringLiteral("Apps/") + desktopId;
        return store().contains(key) ? store().value(key).toBool() : -1;
    }
    void askFromSession(const QString &desktopId, const QDBusMessage &call)
    {
        enqueue({desktopId, kExact, call, appInfo(desktopId), true});
    }

    Q_INVOKABLE void answer(bool allow)
    {
        if (!m_asking)
            return;
        qInfo("Location Services: %s %s", qPrintable(m_current.desktopId), allow ? "allowed" : "not allowed");
        store().setValue(QStringLiteral("Apps/") + m_current.desktopId, allow);
        store().sync();
        reply(m_current, allow);
        // Others waiting for the same app get the same answer.
        for (qsizetype i = m_queue.size() - 1; i >= 0; --i)
            if (m_queue[i].desktopId == m_current.desktopId)
                reply(m_queue.takeAt(i), allow);
        m_asking = false;
        Q_EMIT askingChanged();
        QTimer::singleShot(250, this, &Agent::next);
    }

    // MANGOOS_LOCATION_TEST=desktop-id: ask as if that app had (to see the alert).
    void testAsk(const QString &desktopId)
    {
        enqueue({desktopId, kExact, QDBusMessage(), appInfo(desktopId), false});
    }

Q_SIGNALS:
    void askingChanged();

private:
    struct Request {
        QString desktopId;
        uint requested = 0;
        QDBusMessage call;
        AppInfo info;
        bool session = false;  // asked through Gate
    };
    static void reply(const Request &r, bool allow)
    {
        if (r.call.type() != QDBusMessage::MethodCallMessage)
            return;
        if (r.session)
            QDBusConnection::sessionBus().send(r.call.createReply(QVariant(allow)));
        else
            QDBusConnection::systemBus().send(r.call.createReply({allow, allow ? r.requested : 0u}));
    }
    void enqueue(const Request &r)
    {
        m_queue.enqueue(r);
        if (!m_asking)
            next();
    }
    void next()
    {
        if (m_asking || m_queue.isEmpty())
            return;
        m_current = m_queue.dequeue();
        qInfo("Location Services: asking about %s", qPrintable(m_current.desktopId));
        m_asking = true;
        Q_EMIT askingChanged();
    }
    QQueue<Request> m_queue;
    Request m_current;
    bool m_asking = false;
};

bool Gate::Request(const QString &desktopId)
{
    const int known = m_agent->known(desktopId);
    if (known >= 0)
        return known;
    setDelayedReply(true);
    m_agent->askFromSession(desktopId, message());
    return false;
}

// GeoClue starts on demand and may restart: register with it whenever it's there.
static void registerAgent()
{
    QDBusMessage add = QDBusMessage::createMethodCall(kService, QStringLiteral("/org/freedesktop/GeoClue2/Manager"),
                                                      QStringLiteral("org.freedesktop.GeoClue2.Manager"), QStringLiteral("AddAgent"));
    add << kAgentId;
    const QDBusMessage reply = QDBusConnection::systemBus().call(add, QDBus::Block, 10000);
    if (reply.type() == QDBusMessage::ErrorMessage)
        qWarning("Location Services: GeoClue refused the agent: %s", qPrintable(reply.errorMessage()));
}

int main(int argc, char *argv[])
{
    QGuiApplication app(argc, argv);
    app.setApplicationName(QStringLiteral("mangoos-location-agent"));
    app.setDesktopFileName(kAgentId);
    app.setQuitOnLastWindowClosed(false);

    Agent agent;
    // One per session: autostart and D-Bus activation may both start it.
    Gate gate(&agent);
    QDBusConnection session = QDBusConnection::sessionBus();
    if (!session.registerService(kAgentId))
        return 0;
    session.registerObject(QStringLiteral("/org/mangoos/LocationAgent"), &gate, QDBusConnection::ExportScriptableSlots);
    QDBusConnection bus = QDBusConnection::systemBus();
    if (!bus.registerObject(QStringLiteral("/org/freedesktop/GeoClue2/Agent"), &agent,
                            QDBusConnection::ExportScriptableSlots | QDBusConnection::ExportAllProperties)) {
        qWarning("Location Services: can't serve GeoClue's agent on the system bus");
        return 1;
    }
    registerAgent();
    QDBusServiceWatcher watcher(kService, bus, QDBusServiceWatcher::WatchForRegistration);
    QObject::connect(&watcher, &QDBusServiceWatcher::serviceRegistered, &app, [] { registerAgent(); });

    QQmlApplicationEngine engine;
    engine.rootContext()->setContextProperty(QStringLiteral("agent"), &agent);
    engine.load(QUrl(QStringLiteral("qrc:/qml/LocationAlert.qml")));
    if (engine.rootObjects().isEmpty())
        return 1;
    if (qEnvironmentVariableIsSet("MANGOOS_LOCATION_TEST"))
        QTimer::singleShot(800, &agent, [&agent] { agent.testAsk(qEnvironmentVariable("MANGOOS_LOCATION_TEST")); });
    return app.exec();
}

#include "main.moc"
