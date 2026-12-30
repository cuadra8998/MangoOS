// SPDX-License-Identifier: GPL-2.0-or-later
// Tests MangoOS Text Replacements' logic (textreplace_logic.h): keywords are
// found only as words of their own, and replacements turn into the right
// keystrokes on real keyboard layouts. Run at image build.
#include "../textreplace_logic.h"

#include <QCoreApplication>
#include <cstdio>

using namespace MangoTextReplace;

static int failures = 0;
#define CHECK(cond) do { if (!(cond)) { std::fprintf(stderr, "FAIL line %d: %s\n", __LINE__, #cond); ++failures; } } while (0)

static std::optional<Match> type(Matcher &m, const QString &text)
{
    for (QChar c : text)
        m.typed(QString(c));
    return m.current();
}

static xkb_keymap *layout(xkb_context *ctx, const char *name, const char *variant = "")
{
    xkb_rule_names names{"evdev", "pc105", name, variant, nullptr};
    return xkb_keymap_new_from_names(ctx, &names, XKB_KEYMAP_COMPILE_NO_FLAGS);
}

// What a keystroke list types back, on that layout (Backspace as '\b').
static QString replay(xkb_keymap *keymap, const QList<Stroke> &strokes)
{
    QString out;
    xkb_state *state = xkb_state_new(keymap);
    for (const Stroke &s : strokes) {
        if (s.key == KEY_BACKSPACE) { out += QLatin1Char('\b'); continue; }
        if (s.shift) xkb_state_update_key(state, KEY_LEFTSHIFT + 8, XKB_KEY_DOWN);
        if (s.altGr) xkb_state_update_key(state, KEY_RIGHTALT + 8, XKB_KEY_DOWN);
        char buf[16] = {};
        xkb_state_key_get_utf8(state, s.key + 8, buf, sizeof buf);
        out += QString::fromUtf8(buf);
        if (s.altGr) xkb_state_update_key(state, KEY_RIGHTALT + 8, XKB_KEY_UP);
        if (s.shift) xkb_state_update_key(state, KEY_LEFTSHIFT + 8, XKB_KEY_UP);
    }
    xkb_state_unref(state);
    return out;
}

int main(int argc, char **argv)
{
    QCoreApplication app(argc, argv);
    const QString para = QStringLiteral("SpongeBob SquarePants lives in a pineapple under the sea, in Bikini Bottom! (Fry cook: #1)");
    Matcher m;
    m.setItems({{QStringLiteral("spongebob"), para}, {QStringLiteral("exb"), QStringLiteral("ExtraBIT")},
                {QStringLiteral("exbs"), QStringLiteral("ExtraBITS")}, {QStringLiteral(":shrug"), QStringLiteral("¯\\_(ツ)_/¯")},
                {QStringLiteral("Sig"), QStringLiteral("Cheers")}});

    // A keyword just typed is offered.
    auto r = type(m, QStringLiteral("hello spongebob"));
    CHECK(r && r->from == QStringLiteral("spongebob") && r->to == para);
    // Typing on past it: no longer.
    CHECK(!type(m, QStringLiteral(" ")));
    CHECK(!type(m, QStringLiteral("x")));
    // Part of a longer word: no.
    m.reset();
    CHECK(!type(m, QStringLiteral("xspongebob")));
    // Longest keyword wins.
    m.reset();
    r = type(m, QStringLiteral("exbs"));
    CHECK(r && r->from == QStringLiteral("exbs"));
    m.reset();
    r = type(m, QStringLiteral("exb"));
    CHECK(r && r->from == QStringLiteral("exb"));
    // Case matters.
    m.reset();
    CHECK(!type(m, QStringLiteral("sig")));
    m.reset();
    r = type(m, QStringLiteral("Sig"));
    CHECK(r && r->to == QStringLiteral("Cheers"));
    // Punctuation inside the keyword, after a space.
    m.reset();
    r = type(m, QStringLiteral("ok :shrug"));
    CHECK(r && r->from == QStringLiteral(":shrug"));
    // Backspace fixes a typo, and backing into a keyword offers it again.
    m.reset();
    type(m, QStringLiteral("spongebx"));
    m.backspace();
    r = type(m, QStringLiteral("ob"));
    CHECK(r && r->from == QStringLiteral("spongebob"));
    type(m, QStringLiteral("s"));
    CHECK(!m.current());
    m.backspace();
    CHECK(m.current());
    // A reset (click, cursor key) forgets.
    m.reset();
    type(m, QStringLiteral("spongebo"));
    m.reset();
    CHECK(!type(m, QStringLiteral("b")));
    // What's in a text box, before its cursor.
    CHECK(m.matchAtEnd(QStringLiteral("Hi, spongebob")));
    CHECK(!m.matchAtEnd(QStringLiteral("Hi, spongebobs")));
    CHECK(!m.matchAtEnd(QStringLiteral("Hi,spongebob2")));
    CHECK(m.matchAtEnd(QStringLiteral("(spongebob")));
    CHECK(!m.matchAtEnd(QString()));
    // The buffer stays short.
    m.reset();
    type(m, QString(500, QLatin1Char('a')));
    CHECK(m.buffer().size() <= 10);

    xkb_context *ctx = xkb_context_new(XKB_CONTEXT_NO_FLAGS);
    // US: erase "spongebob", type the paragraph.
    xkb_keymap *us = layout(ctx, "us");
    CHECK(us);
    Keymap km = Keymap::build(us, 0);
    QList<Stroke> strokes = km.replace(Match{QStringLiteral("spongebob"), para});
    CHECK(replay(us, strokes) == QString(9, QLatin1Char('\b')) + para);
    // No keypad keys for symbols the main keys have.
    for (const Stroke &s : strokes) CHECK(!Keymap::isKeypad(s.key));
    // Emoji / characters not on the layout are left out, the rest typed.
    strokes = km.replace(Match{QStringLiteral(":shrug"), QStringLiteral("a🤷b")});
    CHECK(replay(us, strokes) == QString(6, QLatin1Char('\b')) + QStringLiteral("ab"));
    // Line breaks become Return.
    strokes = km.replace(Match{QStringLiteral("x"), QStringLiteral("a\nb")});
    CHECK(strokes.size() == 1 + 3 && strokes.at(2).key == KEY_ENTER);
    // German: z and y swap, @ is AltGr+Q, ä has its own key.
    xkb_keymap *de = layout(ctx, "de");
    CHECK(de);
    Keymap kde = Keymap::build(de, 0);
    const QString deText = QStringLiteral("Grüße an zyx@example.com, Ä!");
    strokes = kde.replace(Match{QStringLiteral("g"), deText});
    CHECK(replay(de, strokes) == QStringLiteral("\b") + deText);
    // French AZERTY.
    xkb_keymap *fr = layout(ctx, "fr");
    Keymap kfr = Keymap::build(fr, 0);
    const QString frText = QStringLiteral("ça va? Très bien: 100 € (été)");   // (AZERTY has no capital Ç key)
    strokes = kfr.replace(Match{QStringLiteral("f"), frText});
    CHECK(replay(fr, strokes) == QStringLiteral("\b") + frText);

    // The saved list: JSON both ways, and the list QSettings left behind.
    const Items saved{{QStringLiteral("brb"), QStringLiteral("be right back, \"soon\"")}, {QStringLiteral("omw"), QStringLiteral("on my way")}};
    CHECK(itemsFromJson(itemsToJson(saved)) == saved);
    CHECK(itemsFromJson(QStringLiteral("[{replace:x, with:y}]")).isEmpty());
    const Items repaired = itemsFromMangled(QStringLiteral("[{replace:spongebob, with:hello, hello hello}, {replace:exb, with:ExtraBIT}]"));
    CHECK(repaired.size() == 2);
    CHECK(repaired.value(0) == std::make_pair(QStringLiteral("spongebob"), QStringLiteral("hello, hello hello")));
    CHECK(repaired.value(1) == std::make_pair(QStringLiteral("exb"), QStringLiteral("ExtraBIT")));
    CHECK(itemsFromMangled(QStringLiteral("[{replace:one, with:only}]")).size() == 1);

    xkb_keymap_unref(us);
    xkb_keymap_unref(de);
    xkb_keymap_unref(fr);
    xkb_context_unref(ctx);
    std::printf(failures ? "textreplace-test: %d failed\n" : "textreplace-test: all passed\n", failures);
    return failures ? 1 : 0;
}
