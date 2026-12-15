// SPDX-License-Identifier: GPL-3.0-or-later
// The reports behind System Information: each comes from the data script as
// JSON, is loaded in the background and kept for the session.
#pragma once
#include <QHash>
#include <QObject>
#include <QVariant>

class Reports : public QObject
{
    Q_OBJECT
    Q_PROPERTY(QVariantMap identity READ identity CONSTANT)
public:
    explicit Reports(QObject *parent = nullptr);
    QVariantMap identity() const { return m_identity; }
    // Load a report (cached after the first time); ready() delivers it.
    Q_INVOKABLE void load(const QString &id);
    // Copy text to the clipboard (Edit > Copy).
    Q_INVOKABLE void copy(const QString &text);
Q_SIGNALS:
    void ready(const QString &id, const QVariant &report);
private:
    QString script() const;
    QVariantMap m_identity;
    QHash<QString, QVariant> m_cache;
};
