// SPDX-License-Identifier: GPL-3.0-or-later
#include "recovery.h"

#include <cmath>
#include <cstdio>
#include <QDateTime>
#include <QDir>
#include <QStandardPaths>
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
    logComputer();
}

// What a report about a failed install needs: the computer, how it
// started, and the MangoOS on this USB stick.
static QString readFirstLine(const QString &path)
{
    QFile f(path);
    return f.open(QIODevice::ReadOnly) ? QString::fromUtf8(f.readLine()).trimmed() : QString();
}

void Recovery::logComputer()
{
    const QString vendor = readFirstLine(QStringLiteral("/sys/class/dmi/id/sys_vendor"));
    const QString product = readFirstLine(QStringLiteral("/sys/class/dmi/id/product_name"));
    const QString version = readFirstLine(QStringLiteral("/sys/class/dmi/id/product_version"));
    if (!vendor.isEmpty() || !product.isEmpty())
        addLog(QStringLiteral("info"), QStringLiteral("Computer: %1 %2 %3").arg(vendor, product, version).trimmed());
    const QString bios = readFirstLine(QStringLiteral("/sys/class/dmi/id/bios_version"));
    if (!bios.isEmpty())
        addLog(QStringLiteral("info"), QStringLiteral("Firmware: %1 %2").arg(readFirstLine(QStringLiteral("/sys/class/dmi/id/bios_vendor")), bios));
    const bool uefi = QFile::exists(QStringLiteral("/sys/firmware/efi"));
    addLog(uefi ? QStringLiteral("info") : QStringLiteral("error"),
           uefi ? QStringLiteral("Started in UEFI mode") : QStringLiteral("Started in legacy (BIOS/CSM) mode: MangoOS needs UEFI"));
    // Secure Boot: the last byte of the SecureBoot EFI variable.
    QFile sb(QStringLiteral("/sys/firmware/efi/efivars/SecureBoot-8be4df61-93ca-11d2-aa0d-00e098032b8c"));
    if (sb.open(QIODevice::ReadOnly)) {
        const QByteArray b = sb.readAll();
        addLog(QStringLiteral("info"), QStringLiteral("Secure Boot: %1").arg(!b.isEmpty() && b.back() == 1 ? QStringLiteral("on") : QStringLiteral("off")));
    }
    QFile mem(QStringLiteral("/proc/meminfo"));
    if (mem.open(QIODevice::ReadOnly)) {
        const QString total = QString::fromUtf8(mem.readLine()).simplified();   // "MemTotal: N kB"
        const double kb = total.section(QLatin1Char(' '), 1, 1).toDouble();
        addLog(QStringLiteral("info"), QStringLiteral("Memory: %1").arg(sizeText(kb * 1024)));
    }
    addLog(QStringLiteral("info"), QStringLiteral("Kernel: %1").arg(readFirstLine(QStringLiteral("/proc/sys/kernel/osrelease"))));
    QFile os(QStringLiteral("/usr/lib/os-release"));
    if (os.open(QIODevice::ReadOnly)) {
        QStringList parts;
        for (const QByteArray &line : os.readAll().split('\n'))
            if (line.startsWith("PRETTY_NAME=") || line.startsWith("IMAGE_VERSION="))
                parts << QString::fromUtf8(line).section(QLatin1Char('='), 1).remove(QLatin1Char('"'));
        if (!parts.isEmpty())
            addLog(QStringLiteral("info"), QStringLiteral("This USB stick: %1").arg(parts.join(QLatin1Char(' '))));
    }
    const QString image = readFirstLine(QStringLiteral("/usr/share/mangoos/install-image"));
    if (!image.isEmpty())
        addLog(QStringLiteral("info"), QStringLiteral("Installs: %1 (the newest when online, else the copy on this USB stick)").arg(image));
}

void Recovery::addLog(const QString &level, const QString &text)
{
    // Also in the system journal (journalctl), for a look from a Terminal.
    std::fprintf(stderr, "Recovery: %s %s\n", qPrintable(level), qPrintable(text));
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
    addLog(QStringLiteral("info"), QStringLiteral("Looking for disks and volumes"));
    auto *p = new QProcess(this);
    connect(p, &QProcess::finished, this, [this, p] {
        const QJsonObject o = QJsonDocument::fromJson(p->readAllStandardOutput()).object();
        for (const QString &l : QString::fromUtf8(p->readAllStandardError()).split(QLatin1Char('\n'), Qt::SkipEmptyParts))
            addLog(QStringLiteral("error"), QStringLiteral("Looking for disks: %1").arg(l.trimmed()));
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
            if (line == QLatin1String("done"))
                continue;
            if (!line.startsWith(QLatin1String("progress "))) {
                if (!line.isEmpty())
                    addLog(QStringLiteral("info"), line);
                continue;
            }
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
    // Its errors as they come, not only at the end.
    connect(m_install, &QProcess::readyReadStandardError, this, [this] {
        const QString chunk = QString::fromUtf8(m_install->readAllStandardError());
        m_installErrors += chunk;
        for (const QString &l : chunk.split(QLatin1Char('\n'), Qt::SkipEmptyParts))
            addLog(QStringLiteral("error"), l.trimmed());
    });
    connect(m_install, &QProcess::errorOccurred, this, [this](QProcess::ProcessError e) {
        if (e == QProcess::FailedToStart)
            addLog(QStringLiteral("error"), QStringLiteral("The installer couldn't start (pkexec %1)").arg(Helper));
    });
    connect(m_install, &QProcess::finished, this, [this](int code, QProcess::ExitStatus status) {
        const QString rest = QString::fromUtf8(m_install->readAllStandardError());
        for (const QString &l : rest.split(QLatin1Char('\n'), Qt::SkipEmptyParts))
            addLog(QStringLiteral("error"), l.trimmed());
        const QString err = (m_installErrors + rest).trimmed();
        m_installErrors.clear();
        addLog(code == 0 ? QStringLiteral("info") : QStringLiteral("error"),
               QStringLiteral("The installer exited with %1%2").arg(code).arg(status == QProcess::CrashExit ? QStringLiteral(" (crashed)") : QString()));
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
    addLog(QStringLiteral("info"), QStringLiteral("Running: pkexec %1").arg(args.join(QLatin1Char(' '))));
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

// A Firefox profile for Recovery: starts on the welcome page, without
// Firefox's welcome tour, "default browser" question, or telemetry.
void Recovery::writeFirefoxProfile(const QString &dir, const QString &page)
{
    QDir().mkpath(dir);
    QFile f(dir + QStringLiteral("/user.js"));
    if (!f.open(QIODevice::WriteOnly | QIODevice::Truncate)) {
        addLog(QStringLiteral("error"), QStringLiteral("Firefox: can't write its settings in %1").arg(dir));
        return;
    }
    const QStringList prefs{
        QStringLiteral("user_pref(\"browser.startup.homepage\", \"%1\");").arg(page),
        QStringLiteral("user_pref(\"browser.startup.page\", 1);"),
        QStringLiteral("user_pref(\"browser.aboutwelcome.enabled\", false);"),
        QStringLiteral("user_pref(\"browser.shell.checkDefaultBrowser\", false);"),
        QStringLiteral("user_pref(\"browser.startup.homepage_override.mstone\", \"ignore\");"),
        QStringLiteral("user_pref(\"startup.homepage_welcome_url\", \"\");"),
        QStringLiteral("user_pref(\"startup.homepage_welcome_url.additional\", \"\");"),
        QStringLiteral("user_pref(\"datareporting.policy.dataSubmissionEnabled\", false);"),
        QStringLiteral("user_pref(\"datareporting.healthreport.uploadEnabled\", false);"),
        QStringLiteral("user_pref(\"toolkit.telemetry.reportingpolicy.firstRun\", false);"),
        QStringLiteral("user_pref(\"trailhead.firstrun.didSeeAboutWelcome\", true);"),
        QStringLiteral("user_pref(\"browser.tabs.firefox-view\", false);"),
    };
    f.write(prefs.join(QLatin1Char('\n')).toUtf8() + "\n");
}

void Recovery::launch(const QString &what, const QString &language)
{
    QString program;
    QStringList args;
    if (what == QLatin1String("firefox")) {
        // On the USB stick's welcome page (iso/live/help), in a profile of
        // its own with Firefox's first-run screens off. The USB stick has
        // Firefox as a package (no Flatpak apps there); the Flatpak, if
        // that's all there is.
        const QString page = QStringLiteral("file:///usr/share/mangoos/recovery-help/index.html");
        const QString profile = QDir::homePath() + QStringLiteral("/.cache/mangoos-recovery-firefox");
        if (!m_test)   // (a test run leaves the real home alone)
            writeFirefoxProfile(profile, page);
        if (!QStandardPaths::findExecutable(QStringLiteral("firefox")).isEmpty()) {
            program = QStringLiteral("firefox");
            args = {QStringLiteral("--no-remote"), QStringLiteral("--profile"), profile, page};
        } else {
            program = QStringLiteral("flatpak");
            args = {QStringLiteral("run"), QStringLiteral("org.mozilla.firefox"), page};
        }
    } else if (what == QLatin1String("diskutility")) {
        program = QStringLiteral("partitionmanager");
    } else if (what == QLatin1String("terminal")) {
        program = QStringLiteral("konsole");
    } else {
        return;
    }
    addLog(QStringLiteral("progress"), QStringLiteral("Opening %1").arg(what == QLatin1String("firefox") ? QStringLiteral("Firefox")
                                       : what == QLatin1String("diskutility") ? QStringLiteral("Disk Utility") : QStringLiteral("Terminal")));
    addLog(QStringLiteral("info"), QStringLiteral("Running: %1 %2").arg(program, args.join(QLatin1Char(' '))).trimmed());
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
    // What it says on the way, in the log (all of it), and how it ended.
    p->setProcessChannelMode(QProcess::MergedChannels);
    connect(p, &QProcess::readyReadStandardOutput, this, [this, p, program] {
        while (p->canReadLine()) {
            const QString line = QString::fromUtf8(p->readLine()).trimmed();
            if (!line.isEmpty())
                addLog(QStringLiteral("info"), QStringLiteral("%1: %2").arg(program, line));
        }
    });
    connect(p, &QProcess::errorOccurred, this, [this, program](QProcess::ProcessError e) {
        if (e == QProcess::FailedToStart)
            addLog(QStringLiteral("error"), QStringLiteral("%1 couldn't be opened: it isn't on this USB stick").arg(program));
    });
    // Disks and volumes as Disk Utility left them, once it closes.
    connect(p, &QProcess::finished, this, [this, p, what, program](int code, QProcess::ExitStatus status) {
        addLog(code == 0 && status == QProcess::NormalExit ? QStringLiteral("info") : QStringLiteral("error"),
               QStringLiteral("%1 closed (exit %2%3)").arg(program).arg(code).arg(status == QProcess::CrashExit ? QStringLiteral(", crashed") : QString()));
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
