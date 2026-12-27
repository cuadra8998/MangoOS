// SPDX-License-Identifier: GPL-3.0-or-later
#include "recovery.h"

#include <cmath>
#include <QDateTime>
#include <QFile>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QCursor>
#include <QKeySequence>
#include <QLocale>
#include <QMenu>
#include <QQuickItem>
#include <QQuickWindow>
#include <QProcessEnvironment>
#include <QTimer>

static const QString Helper = QStringLiteral("/usr/libexec/mangoos-install-helper");

// The helper's guessed stretch: the copy, between 12% and 90%
// (mangoos-install-helper's STAGES).
static bool estimatedOnly(double f)
{
    return f >= 0.12 && f < 0.9;
}

Recovery::Recovery(bool test, QObject *parent)
    : QObject(parent)
    , m_test(test)
{
    addLog(QStringLiteral("info"), QStringLiteral("Recovery started"));
}

void Recovery::addLog(const QString &level, const QString &text)
{
    m_log.append(QVariantMap{{QStringLiteral("time"), QDateTime::currentDateTime().toString(QStringLiteral("MMM d HH:mm:ss"))},
                             {QStringLiteral("level"), level},
                             {QStringLiteral("text"), text}});
    Q_EMIT logChanged();
}

bool Recovery::saveLog(const QUrl &file, const QString &text)
{
    QFile f(file.toLocalFile());
    if (!f.open(QIODevice::WriteOnly | QIODevice::Truncate))
        return false;
    f.write(text.toUtf8());
    return true;
}

// --test: the real disks (the helper's --disks only reads), and on request
// another system beside MangoOS, made up on the real internal disk (its
// real size): MANGOOS_TEST_DISKS=windows or =linux (Windows or Linux with
// free space for MangoOS, plus a USB disk with a volume made in Disk Utility).
void Recovery::addTestDisks()
{
    const QString mode = qEnvironmentVariable("MANGOOS_TEST_DISKS");
    if (mode != QLatin1String("windows") && mode != QLatin1String("linux"))
        return;
    for (QVariant &d : m_disks) {
        QVariantMap m = d.toMap();
        if (m.value(QStringLiteral("removable")).toBool())
            continue;
        m[QStringLiteral("systems")] = QStringList{mode == QLatin1String("linux") ? QStringLiteral("Linux") : QStringLiteral("Windows")};
        m[QStringLiteral("free")] = std::floor(m.value(QStringLiteral("size")).toDouble() * 0.45 / 1048576) * 1048576;
        d = m;
        break;
    }
    m_disks.append(QVariantMap{{QStringLiteral("device"), QStringLiteral("/dev/sdz")},
                               {QStringLiteral("model"), QStringLiteral("USB Disk (test)")},
                               {QStringLiteral("size"), 256060514304.0},
                               {QStringLiteral("removable"), true},
                               {QStringLiteral("systems"), QStringList{}},
                               {QStringLiteral("free"), 0.0}});
    m_volumes.append(QVariantMap{{QStringLiteral("device"), QStringLiteral("/dev/sdz2")},
                                 {QStringLiteral("disk"), QStringLiteral("/dev/sdz")},
                                 {QStringLiteral("label"), QStringLiteral("My MangoOS")},
                                 {QStringLiteral("fstype"), QStringLiteral("btrfs")},
                                 {QStringLiteral("size"), 200000000000.0},
                                 {QStringLiteral("removable"), true}});
}

void Recovery::loadDisks()
{
    auto *p = new QProcess(this);
    connect(p, &QProcess::finished, this, [this, p] {
        const QJsonObject o = QJsonDocument::fromJson(p->readAllStandardOutput()).object();
        m_disks = o.value(QStringLiteral("disks")).toArray().toVariantList();
        m_volumes = o.value(QStringLiteral("volumes")).toArray().toVariantList();
        m_tpm = o.value(QStringLiteral("tpm")).toBool();
        if (m_test)
            addTestDisks();
        for (const QVariant &v : std::as_const(m_volumes)) {
            const QVariantMap m = v.toMap();
            addLog(QStringLiteral("info"), QStringLiteral("Volume %1: %2, %3, %4").arg(m.value(QStringLiteral("device")).toString(),
                   m.value(QStringLiteral("label")).toString(), m.value(QStringLiteral("fstype")).toString(),
                   sizeText(m.value(QStringLiteral("size")).toDouble())));
        }
        for (const QVariant &d : std::as_const(m_disks)) {
            const QVariantMap m = d.toMap();
            addLog(QStringLiteral("info"), QStringLiteral("Disk %1: %2, %3").arg(m.value(QStringLiteral("device")).toString(),
                   m.value(QStringLiteral("model")).toString(), sizeText(m.value(QStringLiteral("size")).toDouble())));
        }
        p->deleteLater();
        Q_EMIT disksChanged();
    });
    // Testing from the source tree: its helper (--disks only reads).
    p->start(m_test && !QFile::exists(Helper) ? QStringLiteral(MANGOOS_SOURCE_HELPER) : Helper, {QStringLiteral("--disks")});
}

QString Recovery::sizeText(double bytes) const
{
    // As macOS: decimal units, two decimals ("256.06 GB").
    const char *units[] = {"bytes", "KB", "MB", "GB", "TB"};
    int u = 0;
    while (bytes >= 1000 && u < 4) {
        bytes /= 1000;
        ++u;
    }
    return QStringLiteral("%1 %2").arg(QLocale().toString(bytes, 'f', u ? 2 : 0), QLatin1String(units[u]));
}

void Recovery::install(const QString &kind, const QString &device)
{
    if (m_install)
        return;
    m_started = QDateTime::currentMSecsSinceEpoch();
    if (m_test) {
        addLog(QStringLiteral("progress"), QStringLiteral("Installing MangoOS (%1) on %2 (test)").arg(kind, device));
        m_install = new QProcess(this);   // stands for the helper
        Q_EMIT installingChanged();
        simulate();
        return;
    }
    m_install = new QProcess(this);
    m_install->setProcessChannelMode(QProcess::SeparateChannels);
    connect(m_install, &QProcess::readyReadStandardOutput, this, [this] {
        while (m_install && m_install->canReadLine()) {
            const QString line = QString::fromUtf8(m_install->readLine()).trimmed();
            if (line.startsWith(QLatin1String("log "))) {
                const QString text = line.mid(4);
                addLog(text.contains(QLatin1String("error"), Qt::CaseInsensitive) ? QStringLiteral("error") : QStringLiteral("info"), text);
                continue;
            }
            if (!line.startsWith(QLatin1String("progress ")))
                continue;
            const double f = line.section(QLatin1Char(' '), 1, 1).toDouble();
            const QString stage = line.section(QLatin1Char(' '), 2);
            if (m_log.isEmpty() || m_log.last().toMap().value(QStringLiteral("text")) != stage)
                addLog(QStringLiteral("progress"), stage);
            // Time left from the pace so far (as macOS's estimate). While
            // MangoOS is copied the helper only guesses its progress (it
            // creeps on a timer), so there is no pace to go by: -2, shown as
            // "Calculating time remaining…", as macOS does.
            const double secs = (QDateTime::currentMSecsSinceEpoch() - m_started) / 1000.0;
            const int left = estimatedOnly(f) ? -2 : f > 0.05 ? qMax(1, int((secs / f) * (1 - f) / 60 + 0.5)) : -1;
            Q_EMIT progress(f, stage, left);
        }
    });
    connect(m_install, &QProcess::finished, this, [this](int code, QProcess::ExitStatus status) {
        const QString err = QString::fromUtf8(m_install->readAllStandardError()).trimmed();
        if (!err.isEmpty())
            for (const QString &l : err.split(QLatin1Char('\n')))
                addLog(QStringLiteral("error"), l);
        addLog(code == 0 ? QStringLiteral("progress") : QStringLiteral("error"),
               code == 0 ? QStringLiteral("Installation complete") : QStringLiteral("Installation stopped"));
        m_install->deleteLater();
        m_install = nullptr;
        Q_EMIT installingChanged();
        Q_EMIT finished(status == QProcess::NormalExit && code == 0, err);
    });
    addLog(QStringLiteral("progress"), kind == QLatin1String("volume") ? QStringLiteral("Installing MangoOS on the volume %1, keeping the layout").arg(device)
                                     : kind == QLatin1String("alongside") ? QStringLiteral("Installing MangoOS in the free space on %1").arg(device)
                                     : QStringLiteral("Erasing %1 and installing MangoOS").arg(device));
    QStringList args{Helper};
    if (kind == QLatin1String("volume"))
        args << QStringLiteral("--volume");
    else if (kind == QLatin1String("alongside"))
        args << QStringLiteral("--alongside");
    args << device;
    m_install->start(QStringLiteral("pkexec"), args);
    Q_EMIT installingChanged();
}

void Recovery::simulate()
{
    // --test: a pretend install over about 20 s.
    auto *timer = new QTimer(m_install);
    auto *f = new double(0);
    connect(timer, &QTimer::timeout, this, [this, timer, f] {
        *f += 0.01;
        if (*f >= 1) {
            timer->stop();
            delete f;
            m_install->deleteLater();
            m_install = nullptr;
            Q_EMIT installingChanged();
            Q_EMIT finished(true, {});
            return;
        }
        if (int(*f * 100) % 10 == 0)
            addLog(QStringLiteral("info"), QStringLiteral("Copying MangoOS: %1%").arg(int(*f * 100)));
        Q_EMIT progress(*f, QStringLiteral("Copying MangoOS"), estimatedOnly(*f) ? -2 : qMax(1, int((1 - *f) * 12)));
    });
    timer->start(200);
}

void Recovery::cancel()
{
    if (!m_install)
        return;
    if (m_test) {
        m_install->deleteLater();
        m_install = nullptr;
        Q_EMIT installingChanged();
        Q_EMIT finished(false, QStringLiteral("cancelled"));
        return;
    }
    m_install->write("cancel\n");
}

void Recovery::launch(const QString &what, const QString &language)
{
    QString program;
    QStringList args;
    if (what == QLatin1String("firefox")) {
        program = QStringLiteral("flatpak");
        args = {QStringLiteral("run"), QStringLiteral("org.mozilla.firefox")};
    } else if (what == QLatin1String("diskutility")) {
        program = QStringLiteral("partitionmanager");
    } else if (what == QLatin1String("terminal")) {
        program = QStringLiteral("konsole");
    } else {
        return;
    }
    addLog(QStringLiteral("info"), QStringLiteral("Opening %1").arg(program));
    if (m_test) {
        qInfo() << "Recovery (test): would open" << program << args << "in" << language;
        return;
    }
    auto *p = new QProcess(this);
    QProcessEnvironment env = QProcessEnvironment::systemEnvironment();
    if (!language.isEmpty()) {
        env.insert(QStringLiteral("LANG"), language + QStringLiteral(".UTF-8"));
        env.insert(QStringLiteral("LANGUAGE"), language);
    }
    p->setProcessEnvironment(env);
    p->setProgram(program);
    p->setArguments(args);
    p->setStandardOutputFile(QProcess::nullDevice());
    p->setStandardErrorFile(QProcess::nullDevice());
    // Disks and volumes as Disk Utility left them, once it closes.
    connect(p, &QProcess::finished, this, [this, p, what] {
        if (what == QLatin1String("diskutility"))
            loadDisks();
        p->deleteLater();
    });
    p->start();
}

void Recovery::restart()
{
    if (m_test) {
        qInfo() << "Recovery (test): would restart";
        return;
    }
    QProcess::startDetached(QStringLiteral("systemctl"), {QStringLiteral("reboot")});
}

void Recovery::shutDown()
{
    if (m_test) {
        qInfo() << "Recovery (test): would shut down";
        return;
    }
    QProcess::startDetached(QStringLiteral("systemctl"), {QStringLiteral("poweroff")});
}

void Recovery::popupMenu(const QVariantList &items, QQuickItem *anchor, qreal dx)
{
    if (m_menu)
        m_menu->close();
    auto *menu = new QMenu;
    menu->setAttribute(Qt::WA_DeleteOnClose);
    for (const QVariant &v : items) {
        const QVariantMap item = v.toMap();
        if (item.value(QStringLiteral("separator")).toBool()) {
            menu->addSeparator();
            continue;
        }
        QAction *action = menu->addAction(item.value(QStringLiteral("text")).toString());
        action->setEnabled(item.value(QStringLiteral("enabled"), true).toBool());
        const QString shortcut = item.value(QStringLiteral("shortcut")).toString();
        if (!shortcut.isEmpty())
            action->setShortcut(QKeySequence(shortcut));
        const QString id = item.value(QStringLiteral("action")).toString();
        connect(action, &QAction::triggered, this, [this, id] { Q_EMIT menuTriggered(id); });
    }
    connect(menu, &QMenu::aboutToHide, this, &Recovery::menuClosed);
    m_menu = menu;
    // Under the title, as a menu bar opens its menus.
    if (anchor && anchor->window()) {
        menu->winId();
        menu->windowHandle()->setTransientParent(anchor->window());
        menu->popup(anchor->mapToGlobal(QPointF(dx, anchor->height())).toPoint());
    } else {
        menu->popup(QCursor::pos());
    }
}
