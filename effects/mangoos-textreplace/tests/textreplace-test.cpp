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
    std::optional<Match> last;
    for (QChar c : text)
        if (auto r = m.typed(QString(c)))
            last = r;
    return last;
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

    // A keyword then a space.
    auto r = type(m, QStringLiteral("hello spongebob "));
    CHECK(r && r->from == QStringLiteral("spongebob"));
    // Part of a longer word: no.
    m.reset();
    CHECK(!type(m, QStringLiteral("xspongebob ")));
    // Longest keyword wins.
    m.reset();
    r = type(m, QStringLiteral("exbs."));
    CHECK(r && r->from == QStringLiteral("exbs"));
    // Case matters.
    m.reset();
    CHECK(!type(m, QStringLiteral("sig ")));
    m.reset();
    r = type(m, QStringLiteral("Sig,"));
    CHECK(r && r->to == QStringLiteral("Cheers"));
    // Punctuation inside the keyword.
    m.reset();
    r = type(m, QStringLiteral("ok :shrug "));
    CHECK(r && r->from == QStringLiteral(":shrug"));
    // Backspace fixes a typo before the space.
    m.reset();
    type(m, QStringLiteral("spongebx"));
    m.backspace();
    r = type(m, QStringLiteral("ob "));
    CHECK(r && r->from == QStringLiteral("spongebob"));
    // Return replaces too.
    m.reset();
    type(m, QStringLiteral("exb"));
    r = m.returnPressed();
    CHECK(r && r->from == QStringLiteral("exb"));
    // A reset (click, cursor key) forgets.
    m.reset();
    type(m, QStringLiteral("spongebob"));
    m.reset();
    CHECK(!type(m, QStringLiteral(" ")));
    // The buffer stays short.
    m.reset();
    type(m, QString(500, QLatin1Char('a')));
    CHECK(m.buffer().size() <= 10);

    xkb_context *ctx = xkb_context_new(XKB_CONTEXT_NO_FLAGS);
    // US: erase "spongebob" and the space, type the paragraph and the space.
    xkb_keymap *us = layout(ctx, "us");
    CHECK(us);
    Keymap km = Keymap::build(us, 0);
    QList<Stroke> strokes = km.replace(Match{QStringLiteral("spongebob"), para}, QStringLiteral(" "));
    CHECK(replay(us, strokes) == QString(10, QLatin1Char('\b')) + para + QLatin1Char(' '));
    // No keypad keys for symbols the main keys have.
    for (const Stroke &s : strokes) CHECK(!Keymap::isKeypad(s.key));
    // Emoji / characters not on the layout are left out, the rest typed.
    strokes = km.replace(Match{QStringLiteral(":shrug"), QStringLiteral("a🤷b")}, QStringLiteral(" "));
    CHECK(replay(us, strokes) == QString(7, QLatin1Char('\b')) + QStringLiteral("ab "));
    // Line breaks become Return.
    strokes = km.replace(Match{QStringLiteral("x"), QStringLiteral("a\nb")}, QStringLiteral(" "));
    CHECK(strokes.size() == 2 + 4 && strokes.at(3).key == KEY_ENTER);
    // German: z and y swap, @ is AltGr+Q, ä has its own key.
    xkb_keymap *de = layout(ctx, "de");
    CHECK(de);
    Keymap kde = Keymap::build(de, 0);
    const QString deText = QStringLiteral("Grüße an zyx@example.com, Ä!");
    strokes = kde.replace(Match{QStringLiteral("g"), deText}, QStringLiteral(" "));
    CHECK(replay(de, strokes) == QStringLiteral("\b\b") + deText + QLatin1Char(' '));
    // French AZERTY.
    xkb_keymap *fr = layout(ctx, "fr");
    Keymap kfr = Keymap::build(fr, 0);
    const QString frText = QStringLiteral("ça va? Très bien: 100 € (été)");   // (AZERTY has no capital Ç key)
    strokes = kfr.replace(Match{QStringLiteral("f"), frText}, QStringLiteral(" "));
    CHECK(replay(fr, strokes) == QStringLiteral("\b\b") + frText + QLatin1Char(' '));

    xkb_keymap_unref(us);
    xkb_keymap_unref(de);
    xkb_keymap_unref(fr);
    xkb_context_unref(ctx);
    std::printf(failures ? "textreplace-test: %d failed\n" : "textreplace-test: all passed\n", failures);
    return failures ? 1 : 0;
}
