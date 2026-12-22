// SPDX-License-Identifier: GPL-3.0-or-later
#include "multidroplink.h"

#include <QJsonArray>
#include <QLocalSocket>
#include <QStandardPaths>
#include <QUrl>

namespace
{
// A whole HTTP/1.1 reply: status and body (chunked or not).
QByteArray dechunk(const QByteArray &body)
{
    QByteArray out;
    int at = 0;
    while (at < body.size()) {
        const int eol = body.indexOf("\r\n", at);
        if (eol < 0) break;
        bool ok = false;
        const int size = body.mid(at, eol - at).split(';').first().trimmed().toInt(&ok, 16);
        if (!ok || size == 0) break;
        out += body.mid(eol + 2, size);
        at = eol + 2 + size + 2;
    }
    return out;
}
} // namespace

MultiDropLink::MultiDropLink(QObject *parent)
    : QObject(parent)
{
    // The service may start after Pantry, or restart: look again now and then.
    m_retry.setInterval(5000);
    connect(&m_retry, &QTimer::timeout, this, &MultiDropLink::probe);
    m_retry.start();
    QTimer::singleShot(0, this, &MultiDropLink::probe);
}

QString MultiDropLink::socketPath()
{
    QString base = QStandardPaths::writableLocation(QStandardPaths::RuntimeLocation);
    return base + QStringLiteral("/multidrop/multidropd.sock");
}

void MultiDropLink::call(const QByteArray &method, const QString &path, const QJsonObject &body, Reply reply)
{
    auto *socket = new QLocalSocket(this);
    auto *data = new QByteArray;
    const QByteArray payload = body.isEmpty() && method == "GET" ? QByteArray() : QJsonDocument(body).toJson(QJsonDocument::Compact);
    connect(socket, &QLocalSocket::connected, socket, [socket, method, path, payload] {
        QByteArray head = method + ' ' + QUrl(path).toEncoded() + " HTTP/1.1\r\nHost: localhost\r\nConnection: close\r\n";
        if (!payload.isEmpty())
            head += "Content-Type: application/json\r\nContent-Length: " + QByteArray::number(payload.size()) + "\r\n";
        socket->write(head + "\r\n" + payload);
    });
    connect(socket, &QLocalSocket::readyRead, socket, [socket, data] { *data += socket->readAll(); });
    auto done = [this, socket, data, reply](bool failed) {
        socket->disconnect();
        socket->deleteLater();
        int status = 0;
        QJsonDocument doc;
        if (!failed) {
            const int split = data->indexOf("\r\n\r\n");
            const QByteArray head = data->left(split);
            QByteArray content = split >= 0 ? data->mid(split + 4) : QByteArray();
            status = head.split(' ').value(1).toInt();
            if (head.toLower().contains("transfer-encoding: chunked")) content = dechunk(content);
            doc = QJsonDocument::fromJson(content);
        }
        delete data;
        if (status == 0) setConnected(false);
        if (reply) reply(status, doc);
    };
    connect(socket, &QLocalSocket::disconnected, socket, [done] { done(false); });
    connect(socket, &QLocalSocket::errorOccurred, socket, [socket, done](QLocalSocket::LocalSocketError) {
        if (socket->state() != QLocalSocket::ConnectedState) done(true);
    });
    socket->connectToServer(socketPath());
}

void MultiDropLink::probe()
{
    if (m_connected) return;
    // Start after what already happened: past offers aren't asked again.
    call("GET", QStringLiteral("/api/history"), {}, [this](int status, const QJsonDocument &doc) {
        if (status != 200 || m_connected) return;
        qint64 seq = 0;
        for (const QJsonValue &v : doc.array()) seq = std::max<qint64>(seq, v.toObject().value(QStringLiteral("seq")).toInteger());
        if (m_seq < 0) m_seq = seq;
        setConnected(true);
        openEvents();
    });
}

void MultiDropLink::setConnected(bool on)
{
    if (m_connected == on) return;
    m_connected = on;
    if (!on && m_events) { m_events->disconnect(); m_events->abort(); m_events->deleteLater(); m_events = nullptr; }
    Q_EMIT connectedChanged(on);
}

void MultiDropLink::openEvents()
{
    m_buffer.clear();
    m_text.clear();
    m_headersDone = false;
    m_events = new QLocalSocket(this);
    connect(m_events, &QLocalSocket::connected, this, [this] {
        m_events->write("GET /api/events?since=" + QByteArray::number(std::max<qint64>(0, m_seq))
                        + " HTTP/1.1\r\nHost: localhost\r\nAccept: text/event-stream\r\n\r\n");
    });
    connect(m_events, &QLocalSocket::readyRead, this, &MultiDropLink::readEvents);
    connect(m_events, &QLocalSocket::disconnected, this, [this] { setConnected(false); });
    connect(m_events, &QLocalSocket::errorOccurred, this, [this] { setConnected(false); });
    m_events->connectToServer(socketPath());
}

void MultiDropLink::readEvents()
{
    m_buffer += m_events->readAll();
    if (!m_headersDone) {
        const int split = m_buffer.indexOf("\r\n\r\n");
        if (split < 0) return;
        m_buffer.remove(0, split + 4);
        m_headersDone = true;
    }
    // aiohttp streams in chunks: take whole ones.
    for (;;) {
        const int eol = m_buffer.indexOf("\r\n");
        if (eol < 0) break;
        bool ok = false;
        const int size = m_buffer.left(eol).split(';').first().trimmed().toInt(&ok, 16);
        if (!ok) { m_buffer.clear(); break; }
        if (m_buffer.size() < eol + 2 + size + 2) break;
        m_text += m_buffer.mid(eol + 2, size);
        m_buffer.remove(0, eol + 2 + size + 2);
    }
    // Server-sent events: blocks split by a blank line, "data: {json}".
    for (int end; (end = m_text.indexOf("\n\n")) >= 0;) {
        const QByteArray block = m_text.left(end);
        m_text.remove(0, end + 2);
        for (const QByteArray &line : block.split('\n')) {
            if (!line.startsWith("data: ")) continue;
            const QJsonObject item = QJsonDocument::fromJson(line.mid(6)).object();
            if (item.isEmpty()) continue;
            m_seq = std::max<qint64>(m_seq, item.value(QStringLiteral("seq")).toInteger());
            Q_EMIT event(item);
        }
    }
}
