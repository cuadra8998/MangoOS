// SPDX-License-Identifier: GPL-3.0-or-later
#include "reports.h"

#include <QClipboard>
#include <QFileInfo>
#include <QGuiApplication>
#include <QJsonDocument>
#include <QProcess>

Reports::Reports(QObject *parent)
    : QObject(parent)
{
    QProcess p;
    p.start(QStringLiteral("python3"), {script(), QStringLiteral("identity")});
    p.waitForFinished(8000);
    m_identity = QJsonDocument::fromJson(p.readAllStandardOutput()).toVariant().toMap();
}

QString Reports::script() const
{
    const QString env = qEnvironmentVariable("MANGOOS_SYSINFO_DATA");
    return env.isEmpty() ? QStringLiteral(DATA_SCRIPT) : env;
}

void Reports::load(const QString &id)
{
    if (m_cache.contains(id)) {
        Q_EMIT ready(id, m_cache.value(id));
        return;
    }
    auto *p = new QProcess(this);
    connect(p, &QProcess::finished, this, [this, p, id] {
        const QVariant report = QJsonDocument::fromJson(p->readAllStandardOutput()).toVariant();
        m_cache.insert(id, report);
        Q_EMIT ready(id, report);
        p->deleteLater();
    });
    p->start(QStringLiteral("python3"), {script(), id});
}

void Reports::copy(const QString &text)
{
    QGuiApplication::clipboard()->setText(text);
}
