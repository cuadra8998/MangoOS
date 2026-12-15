// SPDX-License-Identifier: GPL-3.0-or-later
#include "ldhttp.h"

#include <QFile>
#include <QSslServer>
#include <QSslSocket>
#include <QTcpServer>
#include <QTcpSocket>
#include <QUrl>

namespace
{
constexpr qint64 kMaxBuffered = 32 * 1024 * 1024;  // JSON bodies; uploads stream to disk
constexpr qint64 kChunk = 256 * 1024;

QByteArray reason(int status)
{
    switch (status) {
    case 200: return "OK";
    case 204: return "No Content";
    case 400: return "Bad Request";
    case 401: return "Unauthorized";
    case 403: return "Forbidden";
    case 404: return "Not Found";
    case 409: return "Conflict";
    case 413: return "Payload Too Large";
    case 429: return "Too Many Requests";
    case 500: return "Internal Server Error";
    default: return "Status";
    }
}
} // namespace

// One client connection: requests one after another (keep-alive).
class LdConnection : public QObject
{
public:
    LdConnection(LdHttpServer *server, QTcpSocket *socket)
        : QObject(socket), m_server(server), m_socket(socket)
    {
        connect(socket, &QTcpSocket::readyRead, this, [this] { m_in += m_socket->readAll(); process(); });
        connect(socket, &QTcpSocket::disconnected, this, [this] {
            if (m_state == Body && m_sink) {
                QIODevice *sink = m_sink;
                m_sink = nullptr;
                if (m_server->sinkAborted) m_server->sinkAborted(sink);
            }
            m_closed = true;
            m_socket->deleteLater();
        });
        connect(socket, &QTcpSocket::bytesWritten, this, [this] { pump(); });
    }

    bool open() const { return !m_closed && m_state == Waiting; }

    void reply(int status, const QByteArray &body, const QByteArray &type)
    {
        if (!open()) return;
        QByteArray head = "HTTP/1.1 " + QByteArray::number(status) + ' ' + reason(status) + "\r\n";
        if (!body.isEmpty() || status == 200) head += "Content-Type: " + type + "\r\n";
        head += "Content-Length: " + QByteArray::number(body.size()) + "\r\nConnection: keep-alive\r\n\r\n";
        m_socket->write(head + body);
        next();
    }

    void replyFile(const QString &path, const QByteArray &type, const QByteArray &disposition)
    {
        if (!open()) return;
        auto *file = new QFile(path, this);
        if (!file->open(QIODevice::ReadOnly)) { delete file; reply(404, {}, {}); return; }
        QByteArray head = "HTTP/1.1 200 OK\r\nContent-Type: " + type + "\r\nContent-Length: " + QByteArray::number(file->size()) + "\r\n";
        if (!disposition.isEmpty()) head += "Content-Disposition: " + disposition + "\r\n";
        head += "Connection: keep-alive\r\n\r\n";
        m_socket->write(head);
        m_download = file;
        m_state = Sending;
        pump();
    }

private:
    enum State { Headers, Body, Waiting, Sending };

    void next()
    {
        m_state = Headers;
        m_req = {};
        m_sink = nullptr;
        if (!m_in.isEmpty()) QMetaObject::invokeMethod(this, [this] { process(); }, Qt::QueuedConnection);
    }

    void pump()
    {
        if (m_state != Sending || !m_download) return;
        while (m_socket->bytesToWrite() < 4 * kChunk && !m_download->atEnd())
            m_socket->write(m_download->read(kChunk));
        if (m_download->atEnd() && m_socket->bytesToWrite() == 0) {
            m_download->deleteLater();
            m_download = nullptr;
            next();
        }
    }

    void fail(int status)
    {
        m_socket->write("HTTP/1.1 " + QByteArray::number(status) + ' ' + reason(status) + "\r\nContent-Length: 0\r\nConnection: close\r\n\r\n");
        m_socket->disconnectFromHost();
        m_closed = true;
    }

    void process()
    {
        while (!m_closed) {
            if (m_state == Headers) {
                const qsizetype end = m_in.indexOf("\r\n\r\n");
                if (end < 0) { if (m_in.size() > 64 * 1024) fail(400); return; }
                const QList<QByteArray> lines = m_in.left(end).split('\n');
                m_in.remove(0, end + 4);
                const QList<QByteArray> first = lines.value(0).trimmed().split(' ');
                if (first.size() < 2) { fail(400); return; }
                m_req.method = QString::fromLatin1(first[0]);
                const QUrl url(QString::fromUtf8(first[1]));
                m_req.path = url.path();
                m_req.query = QUrlQuery(url);
                for (int i = 1; i < lines.size(); ++i) {
                    const qsizetype colon = lines[i].indexOf(':');
                    if (colon > 0) m_req.headers.insert(lines[i].left(colon).trimmed().toLower(), lines[i].mid(colon + 1).trimmed());
                }
                m_req.peer = m_socket->peerAddress();
                if (auto *ssl = qobject_cast<QSslSocket *>(m_socket)) m_req.peerCertificate = ssl->peerCertificate();
                m_chunked = m_req.headers.value("transfer-encoding").toLower().contains("chunked");
                m_left = m_chunked ? -1 : m_req.headers.value("content-length", "0").toLongLong();
                m_chunkLeft = 0;
                m_sink = m_server->bodySink ? m_server->bodySink(m_req) : nullptr;
                m_state = Body;
            }
            if (m_state == Body) {
                if (!readBody()) return;
                if (m_sink) { m_sink->close(); m_sink = nullptr; }
                m_state = Waiting;
                if (m_server->handler) m_server->handler(m_req, LdReply(this));
                else reply(404, {}, {});
                if (m_state == Waiting) return;  // answered later
                continue;
            }
            return;  // Waiting or Sending: the rest waits
        }
    }

    void take(const QByteArray &data)
    {
        if (m_sink) { m_sink->write(data); return; }
        m_req.body += data;
    }

    // True once the whole body is in.
    bool readBody()
    {
        if (!m_chunked) {
            const qint64 n = std::min<qint64>(m_left, m_in.size());
            if (!m_sink && m_req.body.size() + n > kMaxBuffered) { fail(413); return false; }
            if (n > 0) { take(m_in.left(n)); m_in.remove(0, n); m_left -= n; }
            return m_left == 0;
        }
        for (;;) {
            if (m_chunkLeft == 0) {
                const qsizetype eol = m_in.indexOf("\r\n");
                if (eol < 0) return false;
                bool ok = false;
                const qint64 size = m_in.left(eol).split(';').value(0).trimmed().toLongLong(&ok, 16);
                if (!ok) { fail(400); return false; }
                if (size == 0) {
                    // "0", any trailers, then an empty line.
                    const qsizetype end = m_in.indexOf("\r\n\r\n", eol);
                    if (end < 0) return false;
                    m_in.remove(0, end + 4);
                    return true;
                }
                m_in.remove(0, eol + 2);
                m_chunkLeft = size + 2;  // data and its CRLF
            }
            const qint64 data = std::min<qint64>(m_chunkLeft - 2, m_in.size());
            if (data > 0) {
                if (!m_sink && m_req.body.size() + data > kMaxBuffered) { fail(413); return false; }
                take(m_in.left(data));
                m_in.remove(0, data);
                m_chunkLeft -= data;
            }
            if (m_chunkLeft > 2) return false;
            if (m_in.size() < 2) return false;
            m_in.remove(0, 2);
            m_chunkLeft = 0;
        }
    }

    LdHttpServer *m_server;
    QTcpSocket *m_socket;
    QByteArray m_in;
    State m_state = Headers;
    LdRequest m_req;
    QIODevice *m_sink = nullptr;
    QFile *m_download = nullptr;
    bool m_chunked = false, m_closed = false;
    qint64 m_left = 0, m_chunkLeft = 0;
};

LdReply::LdReply(LdConnection *c) : m_conn(c) {}
LdConnection *LdReply::conn() const { return static_cast<LdConnection *>(m_conn.data()); }
bool LdReply::isOpen() const { return conn() && conn()->open(); }
void LdReply::send(int status, const QByteArray &body, const QByteArray &type) { if (conn()) conn()->reply(status, body, type); }
void LdReply::sendFile(const QString &path, const QByteArray &type, const QByteArray &disposition) { if (conn()) conn()->replyFile(path, type, disposition); }

LdHttpServer::LdHttpServer(QObject *parent) : QObject(parent) {}
LdHttpServer::~LdHttpServer() { close(); }

bool LdHttpServer::listen(quint16 port, const QSslConfiguration *tls)
{
    close();
    if (tls) {
        auto *ssl = new QSslServer(this);
        ssl->setSslConfiguration(*tls);
        ssl->setHandshakeTimeout(10000);
        // Self-signed on both sides: identities are checked by fingerprint.
        connect(ssl, &QSslServer::sslErrors, this, [](QSslSocket *s, const QList<QSslError> &) { s->ignoreSslErrors(); });
        m_server = ssl;
    } else {
        m_server = new QTcpServer(this);
    }
    connect(m_server, &QTcpServer::pendingConnectionAvailable, this, [this] {
        while (QTcpSocket *s = m_server->nextPendingConnection())
            new LdConnection(this, s);
    });
    if (m_server->listen(QHostAddress::Any, port)) return true;
    return false;
}

void LdHttpServer::close()
{
    if (!m_server) return;
    m_server->close();
    m_server->deleteLater();
    m_server = nullptr;
}

bool LdHttpServer::isListening() const { return m_server && m_server->isListening(); }
QString LdHttpServer::errorString() const { return m_server ? m_server->errorString() : QString(); }
