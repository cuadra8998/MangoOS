// SPDX-License-Identifier: GPL-2.0-or-later
// MangoOS Text Replacements: what's typed, what replaces it, and which keys
// type it. Kept apart from KWin so it can be tested on its own
// (tests/textreplace-test.cpp).
#pragma once

#include <QHash>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QRegularExpression>
#include <QList>
#include <QSet>
#include <QString>

#include <linux/input-event-codes.h>
#include <xkbcommon/xkbcommon.h>

#include <algorithm>
#include <optional>
#include <utility>

namespace MangoTextReplace
{

// One keystroke: an evdev key with Shift and/or AltGr held.
struct Stroke {
    int key = 0;
    bool shift = false;
    bool altGr = false;
    bool operator==(const Stroke &) const = default;
};

struct Match {
    QString from;
    QString to;
};

// The keyword watcher. It keeps only the last few characters typed (as many as
// the longest keyword, plus one) and nothing else. A keyword typed as a word
// of its own, just before the cursor, is offered (current()); its replacement
// is typed only when the suggestion is clicked.
class Matcher
{
public:
    void setItems(QList<std::pair<QString, QString>> items)
    {
        m_items.clear();
        m_longest = 0;
        for (auto &[from, to] : items) {
            if (from.isEmpty())
                continue;
            m_longest = std::max(m_longest, int(from.size()));
            m_items.append({from, to});
        }
        // Longest first: "exbs" before "exb".
        std::stable_sort(m_items.begin(), m_items.end(), [](const auto &a, const auto &b) { return a.first.size() > b.first.size(); });
        m_typed.clear();
    }
    bool isEmpty() const { return m_items.isEmpty(); }
    int longest() const { return m_longest; }
    void reset() { m_typed.clear(); }
    void backspace()
    {
        if (!m_typed.isEmpty())
            m_typed.chop(1);
    }
    // A printable character was typed.
    void typed(const QString &text)
    {
        m_typed += text;
        if (m_typed.size() > m_longest + 1)
            m_typed.remove(0, m_typed.size() - (m_longest + 1));
    }
    // The keyword just before the cursor, typed as a word of its own, if any.
    std::optional<Match> current() const { return matchAtEnd(m_typed); }
    // The same, for the text before the cursor in a text box.
    std::optional<Match> matchAtEnd(const QString &text) const
    {
        for (const auto &[from, to] : m_items) {
            if (!text.endsWith(from))
                continue;
            const qsizetype before = text.size() - from.size() - 1;
            if (before >= 0 && isWordChar(text.at(before)))
                continue;   // the end of a longer word
            return Match{from, to};
        }
        return std::nullopt;
    }
    QString buffer() const { return m_typed; }   // for the tests

private:
    static bool isWordChar(QChar c) { return c.isLetterOrNumber() || c == QLatin1Char('_'); }
    QList<std::pair<QString, QString>> m_items;
    int m_longest = 0;
    QString m_typed;
};

// Which key (and Shift/AltGr) types each character on a keyboard layout.
struct Keymap {
    QHash<uint, Stroke> strokes;
    QSet<int> letterKeys;   // keys whose letter Caps Lock turns

    static Keymap build(xkb_keymap *keymap, xkb_layout_index_t layout)
    {
        Keymap out;
        if (!keymap)
            return out;
        const xkb_mod_index_t shiftMod = xkb_keymap_mod_get_index(keymap, XKB_MOD_NAME_SHIFT);
        const xkb_mod_index_t altGrMod = xkb_keymap_mod_get_index(keymap, "Mod5");
        const xkb_mod_mask_t shiftMask = shiftMod == XKB_MOD_INVALID ? 0 : (1u << shiftMod);
        const xkb_mod_mask_t altGrMask = altGrMod == XKB_MOD_INVALID ? 0 : (1u << altGrMod);
        for (xkb_keycode_t kc = xkb_keymap_min_keycode(keymap); kc <= xkb_keymap_max_keycode(keymap); ++kc) {
            const int key = int(kc) - 8;
            if (key <= 0 || key >= 249)
                continue;
            const xkb_level_index_t levels = xkb_keymap_num_levels_for_key(keymap, kc, layout);
            for (xkb_level_index_t level = 0; level < levels; ++level) {
                const xkb_keysym_t *syms = nullptr;
                if (xkb_keymap_key_get_syms_by_level(keymap, kc, layout, level, &syms) != 1)
                    continue;
                const uint32_t c = xkb_keysym_to_utf32(syms[0]);
                if (c < 0x20 || c == 0x7f)
                    continue;
                xkb_mod_mask_t masks[8];
                const size_t n = xkb_keymap_key_get_mods_for_level(keymap, kc, layout, level, masks, 8);
                for (size_t i = 0; i < n; ++i) {
                    const xkb_mod_mask_t m = masks[i];
                    if (m & ~(shiftMask | altGrMask))
                        continue;   // needs another modifier (Caps Lock, Num Lock…)
                    const Stroke s{key, bool(m & shiftMask), bool(m & altGrMask)};
                    auto it = out.strokes.find(c);
                    // The main keys before the keypad (remote desktops and some
                    // apps treat keypad keys apart), then the fewest modifiers.
                    if (it == out.strokes.end() || cost(s) < cost(*it))
                        out.strokes.insert(c, s);
                    if (QChar::isLetter(c) && QChar::toUpper(c) != QChar::toLower(c))
                        out.letterKeys.insert(key);
                    break;
                }
            }
        }
        return out;
    }

    static bool isKeypad(int key)
    {
        return (key >= KEY_KP7 && key <= KEY_KPDOT) || key == KEY_KPENTER || key == KEY_KPSLASH || key == KEY_KPASTERISK
            || key == KEY_KPEQUAL || key == KEY_KPPLUSMINUS || key == KEY_KPCOMMA || key == KEY_KPLEFTPAREN || key == KEY_KPRIGHTPAREN;
    }
    static int cost(const Stroke &s) { return (isKeypad(s.key) ? 10 : 0) + int(s.shift) + int(s.altGr); }

    // Erase the keyword, then type the replacement. Characters the layout
    // can't type (emoji) are left out.
    QList<Stroke> replace(const Match &m) const
    {
        QList<Stroke> out;
        const qsizetype erase = m.from.toUcs4().size();
        for (qsizetype i = 0; i < erase; ++i)
            out.append(Stroke{KEY_BACKSPACE});
        for (uint c : m.to.toUcs4()) {
            if (c == '\n')
                out.append(Stroke{KEY_ENTER});
            else if (c == '\t')
                out.append(Stroke{KEY_TAB});
            else if (auto it = strokes.constFind(c); it != strokes.constEnd())
                out.append(*it);
        }
        return out;
    }
};

// The list as saved: JSON, [{"replace": ..., "with": ...}].
using Items = QList<std::pair<QString, QString>>;

inline Items itemsFromJson(const QString &json)
{
    Items items;
    const QJsonArray list = QJsonDocument::fromJson(json.toUtf8()).array();
    for (const QJsonValue &v : list)
        items.append({v[QLatin1String("replace")].toString(), v[QLatin1String("with")].toString()});
    return items;
}

inline QString itemsToJson(const Items &items)
{
    QJsonArray list;
    for (const auto &[from, to] : items)
        list.append(QJsonObject{{QStringLiteral("replace"), from}, {QStringLiteral("with"), to}});
    return QString::fromUtf8(QJsonDocument(list).toJson(QJsonDocument::Compact));
}

// The list as it was left after the Dock or Pantry (Qt's QSettings) saved
// mangoosrc, where it used to be kept: the quotes taken out, so no longer
// JSON - [{replace:brb, with:be right back}, {replace:x, with:y}]. Read back
// as well as it can be (a replacement holding "}, {replace:" can't be).
inline Items itemsFromMangled(const QString &text)
{
    Items items;
    static const QRegularExpression item(QStringLiteral(
        "\\{replace:(.*?), with:(.*?)\\}(?=, \\{replace:|\\]\\s*$)"),
        QRegularExpression::DotMatchesEverythingOption);
    for (auto it = item.globalMatch(text.trimmed()); it.hasNext();) {
        const auto m = it.next();
        items.append({m.captured(1), m.captured(2)});
    }
    return items;
}

} // namespace MangoTextReplace
