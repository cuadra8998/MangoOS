// SPDX-License-Identifier: GPL-3.0-or-later
#include "folderlooks.h"
#include "pantryhost.h"
#include <QColor>
#include <QFile>
#include <QJsonDocument>
#include <QJsonObject>
#include <QLocale>
#include <QDir>
#include <QProcess>
#include <QStandardPaths>
#include <QTimer>
#include <KConfigGroup>
#include <KSharedConfig>
#include <memory>
#include <sys/xattr.h>

namespace
{
const char *const LookAttribute = "user.mangoos.folder";
const char *const TagAttribute = "user.xdg.tags";
// macOS's colour tags, the ones a folder takes the colour of.
const QStringList ColorTags = {QStringLiteral("Red"), QStringLiteral("Orange"), QStringLiteral("Yellow"), QStringLiteral("Green"),
                               QStringLiteral("Blue"), QStringLiteral("Purple"), QStringLiteral("Gray")};

QByteArray readAttribute(const QUrl &url, const char *name)
{
    if (!url.isLocalFile())
        return {};
    const QByteArray path = QFile::encodeName(url.toLocalFile());
    char buffer[4096];
    const ssize_t size = getxattr(path.constData(), name, buffer, sizeof(buffer));
    return size > 0 ? QByteArray(buffer, size) : QByteArray();
}

void writeAttribute(const QUrl &url, const char *name, const QByteArray &value)
{
    if (!url.isLocalFile())
        return;
    const QByteArray path = QFile::encodeName(url.toLocalFile());
    if (value.isEmpty())
        removexattr(path.constData(), name);
    else
        setxattr(path.constData(), name, value.constData(), value.size(), 0);
}

QJsonObject readLook(const QUrl &url)
{
    return QJsonDocument::fromJson(readAttribute(url, LookAttribute)).object();
}

void writeLook(const QUrl &url, const QJsonObject &look)
{
    writeAttribute(url, LookAttribute, look.isEmpty() ? QByteArray() : QJsonDocument(look).toJson(QJsonDocument::Compact));
}

// macOS's emoji groups, from Plasma's (Smileys and People are one group there).
int macCategory(quint32 plasma)
{
    switch (plasma) {
    case 1: case 2: return 0;   // Smileys & People
    case 4: return 1;           // Animals & Nature
    case 5: return 2;           // Food & Drink
    case 7: return 3;           // Activity
    case 6: return 4;           // Travel & Places
    case 8: return 5;           // Objects
    case 9: return 6;           // Symbols
    case 10: return 7;          // Flags
    default: return -1;         // skin tones and other parts
    }
}
} // namespace

FolderLooks::FolderLooks(PantryHost *host, QObject *parent)
    : QObject(parent)
    , m_host(host)
{
}

QVariantMap FolderLooks::look(const QUrl &url) const
{
    const QJsonObject look = readLook(url);
    return {{QStringLiteral("custom"), look.value(QStringLiteral("color")).toString()},
            {QStringLiteral("emoji"), look.value(QStringLiteral("emoji")).toString()},
            {QStringLiteral("symbol"), look.value(QStringLiteral("symbol")).toString()}};
}

void FolderLooks::setColor(const QList<QUrl> &urls, const QString &color)
{
    const bool tag = ColorTags.contains(color);
    const bool custom = !tag && QColor::isValidColorName(color);
    for (const QUrl &url : urls) {
        // One colour at a time: the chosen tag replaces any other colour tag.
        QStringList tags = m_host->tags(url);
        for (const QString &name : ColorTags)
            tags.removeAll(name);
        if (tag)
            tags.prepend(color);
        writeAttribute(url, TagAttribute, tags.join(QLatin1Char(',')).toUtf8());
        QJsonObject look = readLook(url);
        if (custom)
            look.insert(QStringLiteral("color"), QColor(color).name());
        else
            look.remove(QStringLiteral("color"));
        writeLook(url, look);
    }
    Q_EMIT m_host->tagsChanged();
    Q_EMIT changed();
}

void FolderLooks::setMark(const QList<QUrl> &urls, const QString &emoji, const QString &symbol)
{
    for (const QUrl &url : urls) {
        QJsonObject look = readLook(url);
        look.remove(QStringLiteral("emoji"));
        look.remove(QStringLiteral("symbol"));
        if (!emoji.isEmpty())
            look.insert(QStringLiteral("emoji"), emoji);
        else if (!symbol.isEmpty())
            look.insert(QStringLiteral("symbol"), symbol);
        writeLook(url, look);
    }
    Q_EMIT changed();
}

QVariantList FolderLooks::emojis() const
{
    if (!m_emojis.isEmpty())
        return m_emojis;
    // Plasma's emoji dictionaries: qCompress'd, then for each emoji its text,
    // name, group and keywords (little-endian lengths, UTF-8 strings).
    const QLocale locale;
    QString path;
    for (const QString &name : {locale.name(), locale.name().section(QLatin1Char('_'), 0, 0), QStringLiteral("en")}) {
        path = QStandardPaths::locate(QStandardPaths::GenericDataLocation, QStringLiteral("plasma/emoji/%1.dict").arg(name));
        if (!path.isEmpty())
            break;
    }
    QFile file(path);
    if (path.isEmpty() || !file.open(QIODevice::ReadOnly))
        return {};
    const QByteArray data = qUncompress(file.readAll());
    qsizetype at = 0;
    auto number = [&](quint32 &out) {
        if (at + 4 > data.size())
            return false;
        out = quint32(uchar(data[at])) | quint32(uchar(data[at + 1])) << 8 | quint32(uchar(data[at + 2])) << 16 | quint32(uchar(data[at + 3])) << 24;
        at += 4;
        return true;
    };
    auto text = [&](QString &out) {
        quint32 size;
        if (!number(size) || at + size > data.size())
            return false;
        out = QString::fromUtf8(data.constData() + at, size);
        at += size;
        return true;
    };
    quint32 count;
    if (!number(count))
        return {};
    for (quint32 i = 0; i < count; ++i) {
        QString emoji, name, keyword;
        quint32 group, keywords;
        if (!text(emoji) || !text(name) || !number(group) || !number(keywords))
            break;
        QStringList words;
        for (quint32 k = 0; k < keywords && text(keyword); ++k)
            words << keyword;
        // Skin-tone variants are left out, as in macOS's grid.
        bool toned = false;
        for (const char32_t c : emoji.toUcs4())
            toned = toned || (c >= 0x1F3FB && c <= 0x1F3FF);
        const int category = macCategory(group);
        if (toned || category < 0)
            continue;
        m_emojis << QVariantMap{{QStringLiteral("e"), emoji}, {QStringLiteral("n"), name},
                                {QStringLiteral("k"), words.join(QLatin1Char(' '))}, {QStringLiteral("c"), category}};
    }
    return m_emojis;
}

// ---- The Colors panel's host (as System Settings' ModuleHost) ----

static KConfigGroup colorsConfig(const QString &file, const QString &group)
{
    KSharedConfig::Ptr config = KSharedConfig::openConfig(file, KConfig::NoGlobals);
    config->reparseConfiguration();
    return config->group(group);
}

QString ColorsHost::readConfig(const QString &file, const QString &group, const QString &key,
                               const QString &fallback) const
{
    return colorsConfig(file, group).readEntry(key, fallback);
}

void ColorsHost::writeConfig(const QString &file, const QString &group, const QString &key,
                             const QString &value) const
{
    KConfigGroup g = colorsConfig(file, group);
    g.writeEntry(key, value, KConfig::Notify);
    g.sync();
}

void ColorsHost::runAsync(const QString &program, const QStringList &args, const QJSValue &callback, int timeoutMs)
{
    QStringList path = qEnvironmentVariable("PATH").split(QLatin1Char(':'));
    path.prepend(QDir::homePath() + QStringLiteral("/.local/bin"));
    const QString exe = QStandardPaths::findExecutable(program, path);
    auto *process = new QProcess(this);
    auto done = std::make_shared<QJSValue>(callback);
    connect(process, &QProcess::finished, this, [process, done](int code, QProcess::ExitStatus status) {
        if (done->isCallable())
            done->call({status == QProcess::NormalExit ? code : -1,
                        QString::fromUtf8(process->readAllStandardOutput()).trimmed(),
                        QString::fromUtf8(process->readAllStandardError()).trimmed()});
        process->deleteLater();
    });
    connect(process, &QProcess::errorOccurred, this, [process, done](QProcess::ProcessError error) {
        if (error != QProcess::FailedToStart)
            return;
        if (done->isCallable())
            done->call({-1, QString(), process->errorString()});
        process->deleteLater();
    });
    if (timeoutMs > 0)
        QTimer::singleShot(timeoutMs, process, [process] { process->kill(); });
    process->start(exe.isEmpty() ? program : exe, args);
}
