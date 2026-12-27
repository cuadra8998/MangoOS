// SPDX-License-Identifier: GPL-3.0-or-later
#include "setup.h"

#include <QCollator>
#include <QCoreApplication>
#include <QDateTime>
#include <QDir>
#include <QFile>
#include <QJsonDocument>
#include <QJsonObject>
#include <QLocale>
#include <QProcess>
#include <QRegularExpression>
#include <QSet>
#include <QStandardPaths>
#include <QTemporaryFile>
#include <QTextStream>
#include <QTimeZone>
#include <QUrl>

#include <pwd.h>

namespace
{
// The languages first in the list, in macOS's order; every other one the
// system has follows, alphabetically.
const QStringList kFirst = {
    QStringLiteral("en_US"), QStringLiteral("en_GB"), QStringLiteral("fr_FR"), QStringLiteral("de_DE"),
    QStringLiteral("es_ES"), QStringLiteral("en_AU"), QStringLiteral("en_IN"), QStringLiteral("zh_CN"),
    QStringLiteral("zh_TW"), QStringLiteral("zh_HK"), QStringLiteral("ja_JP"), QStringLiteral("es_US"),
    QStringLiteral("es_MX"), QStringLiteral("it_IT"), QStringLiteral("nl_NL"), QStringLiteral("ko_KR"),
    QStringLiteral("pt_BR"), QStringLiteral("pt_PT"), QStringLiteral("da_DK"), QStringLiteral("fi_FI"),
    QStringLiteral("nb_NO"), QStringLiteral("sv_SE"), QStringLiteral("ru_RU"), QStringLiteral("pl_PL"),
    QStringLiteral("tr_TR"), QStringLiteral("ar_SA"), QStringLiteral("th_TH"), QStringLiteral("cs_CZ"),
    QStringLiteral("hu_HU"), QStringLiteral("ca_ES"), QStringLiteral("hr_HR"), QStringLiteral("el_GR"),
    QStringLiteral("he_IL"), QStringLiteral("ro_RO"), QStringLiteral("sk_SK"), QStringLiteral("uk_UA"),
    QStringLiteral("id_ID"), QStringLiteral("ms_MY"), QStringLiteral("vi_VN"), QStringLiteral("hi_IN"),
};

// The language's name in itself, as macOS lists it: "English (UK)", "Français".
QString nameOf(const QString &code)
{
    const QLocale l(code);
    QString lang = l.nativeLanguageName();
    if (!lang.isEmpty())
        lang[0] = lang[0].toUpper();
    static const QHash<QString, QString> special = {
        {QStringLiteral("en_US"), QStringLiteral("English")},
        {QStringLiteral("en_GB"), QStringLiteral("English (UK)")},
        {QStringLiteral("en_AU"), QStringLiteral("English (Australia)")},
        {QStringLiteral("en_IN"), QStringLiteral("English (India)")},
        {QStringLiteral("en_CA"), QStringLiteral("English (Canada)")},
        {QStringLiteral("fr_FR"), QStringLiteral("Français")},
        {QStringLiteral("de_DE"), QStringLiteral("Deutsch")},
        {QStringLiteral("es_ES"), QStringLiteral("Español")},
        {QStringLiteral("es_US"), QStringLiteral("Español (EE. UU.)")},
        {QStringLiteral("es_MX"), QStringLiteral("Español (Latinoamérica)")},
        {QStringLiteral("zh_CN"), QStringLiteral("简体中文")},
        {QStringLiteral("zh_TW"), QStringLiteral("繁體中文")},
        {QStringLiteral("zh_HK"), QStringLiteral("繁體中文（香港）")},
        {QStringLiteral("pt_BR"), QStringLiteral("Português (Brasil)")},
        {QStringLiteral("pt_PT"), QStringLiteral("Português (Portugal)")},
        {QStringLiteral("it_IT"), QStringLiteral("Italiano")},
        {QStringLiteral("nl_NL"), QStringLiteral("Nederlands")},
        {QStringLiteral("ja_JP"), QStringLiteral("日本語")},
        {QStringLiteral("ko_KR"), QStringLiteral("한국어")},
    };
    if (special.contains(code))
        return special.value(code);
    // Other variants of a language name their region.
    static const QSet<QString> plain = {QStringLiteral("da_DK"), QStringLiteral("fi_FI"), QStringLiteral("nb_NO"),
                                        QStringLiteral("sv_SE"), QStringLiteral("ru_RU"), QStringLiteral("pl_PL")};
    const QString main = QLocale(l.language()).name();
    if (main == code || plain.contains(code))
        return lang;
    return QStringLiteral("%1 (%2)").arg(lang, l.nativeTerritoryName());
}

QString iso(QLocale::Territory t)
{
    return QLocale::territoryToCode(t);
}
} // namespace

Setup::Setup(bool testMode, QObject *parent)
    : QObject(parent)
    , m_test(testMode)
{
    load();
}

void Setup::load()
{
    // Languages: the UTF-8 locales the system has.
    QProcess p;
    p.start(QStringLiteral("localectl"), {QStringLiteral("list-locales"), QStringLiteral("--no-pager")});
    p.waitForFinished(5000);
    QSet<QString> have;
    for (const QString &line : QString::fromUtf8(p.readAllStandardOutput()).split(QLatin1Char('\n'))) {
        const QString code = line.section(QLatin1Char('.'), 0, 0).trimmed();
        if (code.contains(QLatin1Char('_')) && !code.contains(QLatin1Char('@')))
            have.insert(code);
    }
    if (have.isEmpty())
        have = QSet<QString>(kFirst.begin(), kFirst.end());
    QStringList order;
    for (const QString &c : kFirst)
        if (have.contains(c))
            order << c;
    QStringList rest;
    for (const QString &c : std::as_const(have))
        if (!order.contains(c) && QLocale(c).language() != QLocale::C)
            rest << c;
    QCollator coll;
    std::sort(rest.begin(), rest.end(), [&](const QString &a, const QString &b) { return coll.compare(nameOf(a), nameOf(b)) < 0; });
    QSet<QString> seenNames;
    for (const QString &c : order + rest) {
        const QString n = nameOf(c);
        if (seenNames.contains(n))
            continue;
        seenNames.insert(n);
        m_languages << QVariantMap{{QStringLiteral("code"), c}, {QStringLiteral("name"), n},
                                   {QStringLiteral("english"), QLocale::languageToString(QLocale(c).language())}};
    }

    // Regions: every territory with an ISO code, by name.
    QList<QPair<QString, QString>> regions;
    QSet<QString> seenCodes;
    for (int t = 1; t <= QLocale::LastTerritory; ++t) {
        const auto territory = static_cast<QLocale::Territory>(t);
        const QString code = iso(territory);
        if (code.size() != 2 || seenCodes.contains(code))
            continue;
        seenCodes.insert(code);
        QString name = QLocale::territoryToString(territory);
        // Qt's camel-cased names, as people write them.
        name.replace(QRegularExpression(QStringLiteral("(?<=[a-z])(?=[A-Z])")), QStringLiteral(" "));
        name.replace(QStringLiteral(" And "), QStringLiteral(" & "));
        regions << qMakePair(name, code);
    }
    std::sort(regions.begin(), regions.end(), [&](const auto &a, const auto &b) { return coll.compare(a.first, b.first) < 0; });
    for (const auto &[name, code] : regions)
        m_regions << QVariantMap{{QStringLiteral("code"), code}, {QStringLiteral("name"), name}};

    // Keyboard layouts and variants, from XKB's list.
    QFile lst(QStringLiteral("/usr/share/X11/xkb/rules/evdev.lst"));
    if (lst.open(QIODevice::ReadOnly)) {
        QString section;
        QTextStream in(&lst);
        while (!in.atEnd()) {
            const QString line = in.readLine();
            if (line.startsWith(QLatin1Char('!'))) {
                section = line.mid(1).trimmed();
                continue;
            }
            const QString t = line.trimmed();
            if (t.isEmpty())
                continue;
            const QString key = t.section(QLatin1Char(' '), 0, 0);
            const QString desc = t.mid(key.size()).trimmed();
            if (section == QLatin1String("layout"))
                m_keyboards << QVariantMap{{QStringLiteral("layout"), key}, {QStringLiteral("variant"), QString()}, {QStringLiteral("name"), desc}};
            else if (section == QLatin1String("variant"))
                m_keyboards << QVariantMap{{QStringLiteral("layout"), desc.section(QLatin1Char(':'), 0, 0)},
                                           {QStringLiteral("variant"), key},
                                           {QStringLiteral("name"), desc.section(QLatin1Char(':'), 1).trimmed()}};
        }
    }

    // Time zones and where they are, for the map.
    auto coord = [](const QString &s, int degDigits) {
        const double sign = s.startsWith(QLatin1Char('-')) ? -1 : 1;
        const QString d = s.mid(1);
        double v = d.left(degDigits).toDouble() + d.mid(degDigits, 2).toDouble() / 60.0;
        if (d.size() > degDigits + 2)
            v += d.mid(degDigits + 2, 2).toDouble() / 3600.0;
        return sign * v;
    };
    QFile tab(QStringLiteral("/usr/share/zoneinfo/zone.tab"));
    if (tab.open(QIODevice::ReadOnly)) {
        QTextStream in(&tab);
        while (!in.atEnd()) {
            const QString line = in.readLine();
            if (line.startsWith(QLatin1Char('#')) || line.trimmed().isEmpty())
                continue;
            const QStringList f = line.split(QLatin1Char('\t'));
            if (f.size() < 3)
                continue;
            const QString c = f[1];
            const int split = c.indexOf(QRegularExpression(QStringLiteral("[+-]"), QRegularExpression::NoPatternOption), 1);
            const double lat = coord(c.left(split), 2);
            const double lon = coord(c.mid(split), 3);
            QString city = f[2].section(QLatin1Char('/'), -1);
            city.replace(QLatin1Char('_'), QLatin1Char(' '));
            m_timeZones << QVariantMap{{QStringLiteral("id"), f[2]}, {QStringLiteral("region"), f[0]},
                                       {QStringLiteral("city"), city}, {QStringLiteral("lat"), lat}, {QStringLiteral("lon"), lon}};
        }
    }

    // Account pictures: KDE's.
    const QDir avatars(QStringLiteral("/usr/share/plasma/avatars/photos"));
    for (const QString &f : avatars.entryList({QStringLiteral("*.png"), QStringLiteral("*.jpg")}, QDir::Files, QDir::Name))
        m_avatars << QUrl::fromLocalFile(avatars.filePath(f)).toString();
}

QString Setup::wallpaper() const
{
    // MANGOOS_SETUP_WALLPAPER: try another picture (for testing).
    const QString test = qEnvironmentVariable("MANGOOS_SETUP_WALLPAPER");
    if (!test.isEmpty() && QFile::exists(test))
        return QUrl::fromLocalFile(test).toString();
    // New accounts' wallpaper, "Spirited Away", behind Setup too.
    for (const QString &p : {QStringLiteral("/usr/share/wallpapers/MangoOS-SpiritedAway/contents/images/3840x2160.png"),
                             QStringLiteral("/usr/share/wallpapers/MangoOS-GoldenGate/contents/images/2000x1055.jpg"),
                             QStringLiteral("/usr/share/wallpapers/MangoOS-Lagoon/contents/images/3840x2160.jpg"),
                             QStringLiteral("/usr/share/wallpapers/Next/contents/images/1920x1080.png")})
        if (QFile::exists(p))
            return QUrl::fromLocalFile(p).toString();
    return {};
}

QString Setup::regionFor(const QString &locale) const
{
    return locale.section(QLatin1Char('_'), 1, 1).left(2);
}

QVariantMap Setup::keyboardFor(const QString &locale) const
{
    static const QHash<QString, QPair<QString, QString>> special = {
        {QStringLiteral("en_US"), {QStringLiteral("us"), {}}}, {QStringLiteral("en_GB"), {QStringLiteral("gb"), {}}},
        {QStringLiteral("en_AU"), {QStringLiteral("us"), {}}}, {QStringLiteral("en_IN"), {QStringLiteral("us"), {}}},
        {QStringLiteral("zh_CN"), {QStringLiteral("us"), {}}}, {QStringLiteral("zh_TW"), {QStringLiteral("us"), {}}},
        {QStringLiteral("zh_HK"), {QStringLiteral("us"), {}}}, {QStringLiteral("ja_JP"), {QStringLiteral("jp"), {}}},
        {QStringLiteral("ko_KR"), {QStringLiteral("kr"), {}}}, {QStringLiteral("es_US"), {QStringLiteral("us"), {}}},
        {QStringLiteral("es_MX"), {QStringLiteral("latam"), {}}}, {QStringLiteral("pt_BR"), {QStringLiteral("br"), {}}},
        {QStringLiteral("da_DK"), {QStringLiteral("dk"), {}}}, {QStringLiteral("sv_SE"), {QStringLiteral("se"), {}}},
        {QStringLiteral("nb_NO"), {QStringLiteral("no"), {}}}, {QStringLiteral("cs_CZ"), {QStringLiteral("cz"), {}}},
        {QStringLiteral("uk_UA"), {QStringLiteral("ua"), {}}}, {QStringLiteral("el_GR"), {QStringLiteral("gr"), {}}},
        {QStringLiteral("he_IL"), {QStringLiteral("il"), {}}}, {QStringLiteral("ar_SA"), {QStringLiteral("ara"), {}}},
        {QStringLiteral("hi_IN"), {QStringLiteral("in"), {}}}, {QStringLiteral("vi_VN"), {QStringLiteral("vn"), {}}},
    };
    QString layout = special.value(locale).first;
    if (layout.isEmpty())
        layout = regionFor(locale).toLower();
    QString name;
    for (const QVariant &v : m_keyboards) {
        const QVariantMap k = v.toMap();
        if (k.value(QStringLiteral("layout")) == layout && k.value(QStringLiteral("variant")).toString().isEmpty()) {
            name = k.value(QStringLiteral("name")).toString();
            break;
        }
    }
    if (name.isEmpty()) {
        layout = QStringLiteral("us");
        name = QStringLiteral("English (US)");
    }
    return {{QStringLiteral("layout"), layout}, {QStringLiteral("variant"), QString()}, {QStringLiteral("name"), name}};
}

QString Setup::timeZoneFor(const QString &region) const
{
    // The region's most populous zone is listed first in zone.tab for most
    // countries; a few need a better guess.
    static const QHash<QString, QString> special = {
        {QStringLiteral("US"), QStringLiteral("America/Los_Angeles")}, {QStringLiteral("CA"), QStringLiteral("America/Toronto")},
        {QStringLiteral("AU"), QStringLiteral("Australia/Sydney")},    {QStringLiteral("BR"), QStringLiteral("America/Sao_Paulo")},
        {QStringLiteral("RU"), QStringLiteral("Europe/Moscow")},       {QStringLiteral("MX"), QStringLiteral("America/Mexico_City")},
        {QStringLiteral("ES"), QStringLiteral("Europe/Madrid")},       {QStringLiteral("CN"), QStringLiteral("Asia/Shanghai")},
    };
    if (special.contains(region))
        return special.value(region);
    for (const QVariant &v : m_timeZones)
        if (v.toMap().value(QStringLiteral("region")) == region)
            return v.toMap().value(QStringLiteral("id")).toString();
    return QStringLiteral("UTC");
}

QString Setup::languageName(const QString &locale) const
{
    return nameOf(locale);
}

QString Setup::regionName(const QString &code) const
{
    for (const QVariant &v : m_regions)
        if (v.toMap().value(QStringLiteral("code")) == code)
            return v.toMap().value(QStringLiteral("name")).toString();
    return code;
}

QString Setup::timeZoneName(const QString &id) const
{
    // "Afghanistan Time", "Greenwich Mean Time": the zone's long generic name.
    const QTimeZone zone(id.toUtf8());
    return zone.isValid() ? zone.displayName(QTimeZone::GenericTime, QTimeZone::LongName) : id;
}

QString Setup::accountNameFor(const QString &fullName) const
{
    QString s = fullName.normalized(QString::NormalizationForm_KD).toLower();
    QString out;
    for (const QChar c : s)
        if ((c >= QLatin1Char('a') && c <= QLatin1Char('z')) || (c >= QLatin1Char('0') && c <= QLatin1Char('9')))
            out += c;
    if (!out.isEmpty() && out[0].isDigit())
        out.prepend(QLatin1Char('u'));
    return out.left(32);
}

bool Setup::accountNameTaken(const QString &name) const
{
    return !name.isEmpty() && getpwnam(name.toUtf8().constData()) != nullptr;
}

QString Setup::clock() const
{
    return QLocale().toString(QTime::currentTime(), QLocale::ShortFormat);
}

void Setup::finish(const QVariantMap &choices)
{
    const QByteArray json = QJsonDocument(QJsonObject::fromVariantMap(choices)).toJson(QJsonDocument::Indented);
    if (m_test) {
        QVariantMap shown = choices;
        if (shown.contains(QStringLiteral("password")))
            shown[QStringLiteral("password")] = QStringLiteral("(hidden)");
        qInfo().noquote() << "Setup Assistant (test): would apply\n" << QJsonDocument(QJsonObject::fromVariantMap(shown)).toJson();
        Q_EMIT finished(true, {});
        return;
    }
    // The choices go to the helper on its standard input (the password too),
    // never in a file or on a command line.
    auto *helper = new QProcess(this);
    connect(helper, &QProcess::finished, this, [this, helper](int code, QProcess::ExitStatus status) {
        const QString err = QString::fromUtf8(helper->readAllStandardError()).trimmed();
        helper->deleteLater();
        Q_EMIT finished(status == QProcess::NormalExit && code == 0, err);
    });
    helper->start(QStringLiteral("pkexec"), {QStringLiteral("/usr/libexec/mangoos-setup-helper")});
    helper->write(json);
    helper->closeWriteChannel();
}

void Setup::start()
{
    if (m_test) {
        qInfo() << "Setup Assistant (test): would log in to the new account";
        QCoreApplication::quit();
        return;
    }
    // The helper ends this session; the login manager then logs in the new
    // account once. Started as this app's child, not detached: pkexec
    // refuses a process whose parent is gone ("dead parents"), and a
    // detached one's is.
    auto *helper = new QProcess(this);
    connect(helper, &QProcess::finished, this, [helper](int code, QProcess::ExitStatus) {
        if (code != 0)
            qWarning().noquote() << "Setup Assistant: couldn't log in to the new account:"
                                 << QString::fromUtf8(helper->readAllStandardError()).trimmed();
        helper->deleteLater();
    });
    helper->start(QStringLiteral("pkexec"), {QStringLiteral("/usr/libexec/mangoos-setup-helper"), QStringLiteral("--start")});
}
