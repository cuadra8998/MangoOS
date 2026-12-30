// SPDX-License-Identifier: GPL-2.0-or-later
// MangoOS Text Replacements: macOS's Keyboard > Text Replacements, typed.
//
// Type a keyword (System Settings > Keyboard > Text Replacements…) and, as on
// macOS, it's highlighted (selected in the text box, Shift+Left letter by
// letter; typing on unselects it first, SelectionFilter) and a bubble under it
// shows its replacement (bubble/). Click the bubble and the keyword is erased and the replacement
// typed out key by key through a virtual keyboard, in the keyboard layout in
// use; click its × or keep typing and nothing changes. Nothing is pasted, so
// it works in boxes that don't allow pasting (remote desktops, some web forms
// and work apps). The switch in that sheet turns it on and off.
//
// The list is mangoos-textreplacementsrc [TextReplacements]: Items (JSON,
// [{replace, with}]) and Enabled. It has a file of its own: in mangoosrc,
// where it used to be, the Dock and Pantry (Qt's QSettings) took the JSON's
// quotes out whenever they saved, and the list read as empty after a
// restart. moveOldList() brings an old list over, repaired (2026-12-30). A keyword counts when it's typed as a word of its own (after
// the start of what's being typed, or a space or punctuation), matched
// exactly, case included (textreplace_logic.h).
//
// Keywords are found in what the focused text box says it holds (Wayland's
// text-input: so a fixed typo or a click back after a keyword counts), and the
// bubble goes where it says its cursor is. An app that doesn't say gets the
// keys typed watched instead, and the bubble under the pointer, unselected.
// Password boxes are never read.
//
// KWin sees every key anyway; this keeps only the last few characters typed
// (as many as the longest keyword, plus one), in memory, and forgets them on a
// click, a change of window, a shortcut or a cursor key. Nothing is saved.
//
// Characters the keyboard layout can't type (emoji, for one) are left out:
// a keystroke can only be a key the layout has.
//
// This is an effect only to be loaded the way KWin loads its plugins; it
// draws nothing itself.
#include "textreplace_logic.h"

#include <effect/effect.h>
#include <effect/effecthandler.h>
#include <core/inputdevice.h>
#include <input.h>
#include <input_event.h>
#include <input_event_spy.h>
#include <keyboard_input.h>
#include <core/output.h>
#include <wayland/seat.h>
#include <wayland/surface.h>
#include <wayland/textinput_v2.h>
#include <wayland/textinput_v3.h>
#include <wayland_server.h>
#include <window.h>
#include <workspace.h>
#include <xkb.h>

#include <KConfigGroup>
#include <KConfigWatcher>
#include <KSharedConfig>

#include <QDBusConnection>
#include <QDBusMessage>
#include <QDBusPendingCall>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QTimer>

#include <fcntl.h>
#include <linux/uinput.h>
#include <sys/ioctl.h>
#include <unistd.h>

#include <cmath>
#include <cstring>
#include <optional>

namespace KWin
{

using MangoTextReplace::Keymap;
using MangoTextReplace::Matcher;
using MangoTextReplace::Stroke;

namespace
{
const char deviceName[] = "MangoOS Text Replacements";
const QString bubbleService = QStringLiteral("org.mangoos.TextReplace");
const QString bubblePath = QStringLiteral("/Bubble");
const QString bubbleInterface = QStringLiteral("org.mangoos.TextReplace");
constexpr int charIntervalMs = 4;   // one character per tick: fast, and apps keep up
}

// The virtual keyboard the replacements are typed on (uinput: the session's
// user may use it, so KWin can as well). Made the first time it's needed.
class VirtualKeyboard
{
public:
    ~VirtualKeyboard()
    {
        if (m_fd >= 0) {
            ioctl(m_fd, UI_DEV_DESTROY);
            close(m_fd);
        }
    }
    // True once the device exists; false if it couldn't be made.
    bool ensure()
    {
        if (m_fd >= 0)
            return true;
        m_fd = open("/dev/uinput", O_WRONLY | O_NONBLOCK | O_CLOEXEC);
        if (m_fd < 0)
            return false;
        ioctl(m_fd, UI_SET_EVBIT, EV_KEY);
        ioctl(m_fd, UI_SET_EVBIT, EV_SYN);
        for (int key = 1; key < 249; ++key)
            ioctl(m_fd, UI_SET_KEYBIT, key);
        uinput_setup setup{};
        setup.id.bustype = BUS_VIRTUAL;
        setup.id.vendor = 0x4d47;    // "MG"
        setup.id.product = 0x5452;   // "TR"
        std::strncpy(setup.name, deviceName, UINPUT_MAX_NAME_SIZE - 1);
        if (ioctl(m_fd, UI_DEV_SETUP, &setup) < 0 || ioctl(m_fd, UI_DEV_CREATE) < 0) {
            close(m_fd);
            m_fd = -1;
            return false;
        }
        m_fresh = true;
        return true;
    }
    // A device just made needs a moment before KWin has added it.
    bool takeFresh()
    {
        const bool fresh = m_fresh;
        m_fresh = false;
        return fresh;
    }
    void stroke(const Stroke &s)
    {
        if (s.shift)
            key(KEY_LEFTSHIFT, true);
        if (s.altGr)
            key(KEY_RIGHTALT, true);
        key(s.key, true);
        key(s.key, false);
        if (s.altGr)
            key(KEY_RIGHTALT, false);
        if (s.shift)
            key(KEY_LEFTSHIFT, false);
    }

    void key(int code, bool down)
    {
        send(EV_KEY, code, down ? 1 : 0);
        send(EV_SYN, SYN_REPORT, 0);
    }
private:
    void send(int type, int code, int value)
    {
        input_event ev{};
        ev.type = type;
        ev.code = code;
        ev.value = value;
        if (write(m_fd, &ev, sizeof(ev)) < 0) {
            // A full buffer drops the event; the pacing keeps it from filling.
        }
    }
    int m_fd = -1;
    bool m_fresh = false;
};

class TextReplaceEffect;

// While the keyword is selected, keys go through here first: typing on
// unselects it before the key, so the keyword isn't typed over.
class SelectionFilter : public InputEventFilter
{
public:
    explicit SelectionFilter(TextReplaceEffect *effect)
        : InputEventFilter(InputFilterOrder::InputMethod)
        , m_effect(effect)
    {
    }
    bool keyboardKey(KeyboardKeyEvent *event) override;

private:
    TextReplaceEffect *m_effect;
};

class TextReplaceEffect : public Effect, public InputEventSpy
{
    Q_OBJECT
public:
    TextReplaceEffect()
        : m_config(KSharedConfig::openConfig(QStringLiteral("mangoos-textreplacementsrc"), KConfig::SimpleConfig))
        , m_watcher(KConfigWatcher::create(m_config))
    {
        moveOldList();
        connect(m_watcher.data(), &KConfigWatcher::configChanged, this, [this](const KConfigGroup &group) {
            if (group.name() == QLatin1String("TextReplacements"))
                readConfig();
        });
        readConfig();
        input()->installInputEventSpy(this);
        input()->installInputEventFilter(&m_filter);
        connect(workspace(), &Workspace::windowActivated, this, [this] { forget(); });
        m_ticker.setInterval(charIntervalMs);
        connect(&m_ticker, &QTimer::timeout, this, &TextReplaceEffect::tick);
        auto bus = QDBusConnection::sessionBus();
        bus.connect(bubbleService, bubblePath, bubbleInterface, QStringLiteral("Accepted"), this, SLOT(accepted()));
        bus.connect(bubbleService, bubblePath, bubbleInterface, QStringLiteral("Dismissed"), this, SLOT(dismissed()));
        // What's in the focused text box, as the app reports it.
        if (SeatInterface *seat = waylandServer()->seat())
            connect(seat, &SeatInterface::focusedTextInputSurfaceChanged, this, &TextReplaceEffect::bindTextInput);
        bindTextInput();
    }
    ~TextReplaceEffect() override
    {
        input()->uninstallInputEventSpy(this);
        input()->uninstallInputEventFilter(&m_filter);
        hideBubble();
    }
    static bool supported()
    {
        return effects->waylandDisplay() != nullptr;
    }
    bool isActive() const override
    {
        return false;
    }

    void pointerButton(PointerButtonEvent *event) override
    {
        // A click on the bubble is the bubble's; anywhere else, the cursor may
        // move (a text box that reports its text says where, and that's checked).
        if (m_offer && m_bubbleArea.contains(event->position))
            return;
        forget();
    }

    void keyboardKey(KeyboardKeyEvent *event) override
    {
        if (event->device && event->device->name() == QLatin1String(deviceName))
            return;   // our own typing
        const int code = int(event->nativeScanCode);
        if (event->state == KeyboardKeyState::Released) {
            m_held.remove(code);
            if (m_held.isEmpty() && m_waiting)
                startTyping();
            return;
        }
        if (event->state == KeyboardKeyState::Pressed)
            m_held.insert(code);
        if (!m_enabled || m_matcher.isEmpty() || m_selecting || m_selected)
            return;   // (while the keyword is selected, filterKey has the keys)
        if (m_typing || m_waiting) {   // typed over it: stop
            cancel();
            return;
        }
        if (event->key == Qt::Key_Escape && m_offer) {   // not this time
            dismissed();
            return;
        }
        if (fieldReports())
            return;   // the text box says what's in it (fieldChanged)
        if (event->modifiers & (Qt::ControlModifier | Qt::MetaModifier | Qt::AltModifier)) {
            forget();   // a shortcut
            return;
        }
        switch (event->key) {
        case Qt::Key_Backspace:
            m_matcher.backspace();
            if (!m_carets.isEmpty())
                m_carets.removeLast();
            update();
            return;
        case Qt::Key_Return: case Qt::Key_Enter:
        case Qt::Key_Left: case Qt::Key_Right: case Qt::Key_Up: case Qt::Key_Down:
        case Qt::Key_Home: case Qt::Key_End: case Qt::Key_PageUp: case Qt::Key_PageDown:
        case Qt::Key_Tab: case Qt::Key_Backtab: case Qt::Key_Escape: case Qt::Key_Delete:
            forget();
            return;
        default:
            break;
        }
        const QString text = event->text;
        if (text.isEmpty() || !text.at(0).isPrint())
            return;
        // Where the cursor was before this character: a keyword's left edge.
        m_carets.append(caret());
        while (m_carets.size() > m_matcher.longest() + 1)
            m_carets.removeFirst();
        m_matcher.typed(text);
        update();
    }

private Q_SLOTS:
    // The bubble was clicked: erase the keyword and type its replacement.
    void accepted()
    {
        if (!m_offer)
            return;
        const auto match = *m_offer;
        const bool selected = m_selected;
        stopSelecting();
        hideBubble();
        m_matcher.reset();
        m_carets.clear();
        Xkb *xkb = input()->keyboard()->xkb();
        m_keymap = Keymap::build(xkb ? xkb->keymap() : nullptr, xkb ? xkb->currentLayout() : 0);
        m_strokes = m_keymap.replace(match);
        if (selected)   // the keyword is selected: typing replaces it, no erasing
            m_strokes.remove(0, match.from.toUcs4().size());
        m_waiting = true;
        if (m_held.isEmpty())
            startTyping();
    }
    // Its × was clicked, or Esc pressed: not this time. In a text box that
    // reports its text, it comes back once that text changes.
    void dismissed()
    {
        if (const auto before = m_selected ? selectedBefore() : fieldBefore())
            m_dismissedAt = *before;
        if (m_selecting || m_selected)
            unselect();
        hideBubble();
        m_matcher.reset();
        m_carets.clear();
    }

    // Follow the focused text box (Wayland's text-input).
    void bindTextInput()
    {
        for (const auto &c : std::as_const(m_tiConnections))
            disconnect(c);
        m_tiConnections.clear();
        m_caretAt.clear();
        m_reports = false;
        m_dismissedAt.clear();
        SeatInterface *seat = waylandServer()->seat();
        TextInputV3Interface *ti = seat ? seat->textInputV3() : nullptr;
        if (!ti)
            return;
        m_tiConnections << connect(ti, &TextInputV3Interface::stateCommitted, this, &TextReplaceEffect::fieldChanged)
                        << connect(ti, &TextInputV3Interface::enabledChanged, this, &TextReplaceEffect::fieldChanged);
    }

    // The text box changed (a key, a click, a paste): is there a keyword just
    // before its cursor? Read off its text, so a fixed typo or a click back
    // after a keyword counts too.
    void fieldChanged()
    {
        if (!m_enabled || m_matcher.isEmpty() || m_typing || m_selecting)
            return;
        if (m_selected) {
            if (selectionHolds())
                return;   // still the keyword, selected: the bubble stays put
            stopSelecting();   // clicked away, or changed: look again
        }
        TextInputV3Interface *ti = textInput();
        if (!ti) {
            hideBubble();
            return;
        }
        if (!ti->surroundingText().isEmpty() || ti->surroundingTextCursorPosition() > 0)
            m_reports = true;
        const auto before = fieldBefore();
        if (!before) {
            if (m_reports)
                hideBubble();
            return;
        }
        // Where the cursor is at each place in the text: a keyword's left edge.
        m_caretAt.insert(before->size(), caret());
        if (*before != m_dismissedAt)
            m_dismissedAt.clear();
        const auto match = m_matcher.matchAtEnd(*before);
        if (!match || !m_dismissedAt.isEmpty()) {
            hideBubble();
            return;
        }
        m_offer = match;
        m_wordStart = m_caretAt.value(before->size() - match->from.size());
        showBubble();
        select(*match);
    }

    // Select the keyword in the text box (Shift+Left, letter by letter), so it
    // shows highlighted the way the app highlights text.
    void select(const MangoTextReplace::Match &match)
    {
        // The box as it is: Firefox (and other GTK apps) never say where a
        // selection starts, only the cursor, so selectionHolds() checks the
        // text against this instead (2026-12-30).
        m_selText.clear();
        if (TextInputV3Interface *ti = textInput()) {
            m_selText = ti->surroundingText().toUtf8();
            m_selEnd = ti->surroundingTextCursorPosition();
            m_selStart = m_selEnd - match.from.toUtf8().size();
        }
        m_strokes.clear();
        for (qsizetype i = 0, n = match.from.toUcs4().size(); i < n; ++i)
            m_strokes.append(Stroke{KEY_LEFT, true});
        m_selecting = true;
        m_waiting = true;
        if (m_held.isEmpty())
            startTyping();
    }

    // The selection is still the keyword: from the cursor (its start) to the
    // anchor (its end), with nothing but a word boundary before it.
    bool selectionHolds() const
    {
        TextInputV3Interface *ti = textInput();
        if (!ti || !m_offer)
            return false;
        const QByteArray text = ti->surroundingText().toUtf8();
        const qint32 cursor = ti->surroundingTextCursorPosition(), anchor = ti->surroundingTextSelectionAnchor();
        if (anchor == cursor && !m_selText.isEmpty())
            // The app doesn't report selections: the same text, the cursor
            // at the keyword's start (or its end), is taken as still selected.
            return text == m_selText && (cursor == m_selStart || cursor == m_selEnd);
        if (cursor < 0 || anchor <= cursor || anchor > text.size())
            return false;
        const QString before = QString::fromUtf8(text.left(anchor));
        const auto match = m_matcher.matchAtEnd(before);
        return match && match->from == m_offer->from && QString::fromUtf8(text.mid(cursor, anchor - cursor)) == match->from;
    }

    // The text up to the selection's end: what's before the cursor once unselected.
    std::optional<QString> selectedBefore() const
    {
        TextInputV3Interface *ti = textInput();
        if (!ti)
            return std::nullopt;
        if (ti->surroundingTextSelectionAnchor() == ti->surroundingTextCursorPosition() && !m_selText.isEmpty())
            return QString::fromUtf8(m_selText.left(m_selEnd));   // (an app that doesn't report selections)
        return QString::fromUtf8(ti->surroundingText().toUtf8().left(ti->surroundingTextSelectionAnchor()));
    }

    // Unselect: Right puts the cursor back at the selection's end, after the keyword.
    void unselect()
    {
        const bool selected = m_selected || (m_selecting && m_next > 0);
        stopSelecting();
        if (selected && m_keyboard.ensure())
            m_keyboard.stroke(Stroke{KEY_RIGHT});
    }

    void stopSelecting()
    {
        if (m_selecting) {
            m_ticker.stop();
            m_strokes.clear();
            m_typing = false;
            m_waiting = false;
        }
        m_selecting = false;
        m_selected = false;
    }

public:
    // Keys while the keyword is selected (SelectionFilter). True: taken.
    bool filterKey(KeyboardKeyEvent *event)
    {
        if (event->device && event->device->name() == QLatin1String(deviceName))
            return false;   // our own typing
        const int code = int(event->nativeScanCode);
        if (event->state == KeyboardKeyState::Released)
            return m_swallowed.remove(code);
        if (event->state == KeyboardKeyState::Repeated)
            return m_swallowed.contains(code);
        if (!m_selecting && !m_selected)
            return false;
        switch (code) {
        case KEY_LEFTSHIFT: case KEY_RIGHTSHIFT: case KEY_LEFTCTRL: case KEY_RIGHTCTRL:
        case KEY_LEFTALT: case KEY_RIGHTALT: case KEY_LEFTMETA: case KEY_RIGHTMETA: case KEY_CAPSLOCK:
            return false;   // on their own, nothing to the text
        case KEY_LEFT: case KEY_RIGHT: case KEY_UP: case KEY_DOWN: case KEY_HOME: case KEY_END:
        case KEY_PAGEUP: case KEY_PAGEDOWN:
            stopSelecting();   // moving the cursor: the app unselects
            hideBubble();
            return false;
        case KEY_ESC:
            m_swallowed.insert(code);
            dismissed();
            return true;
        default:
            break;
        }
        if (event->modifiers & (Qt::ControlModifier | Qt::MetaModifier | Qt::AltModifier))
            return false;   // a shortcut (Ctrl+C copies the keyword, say)
        // Typing on: unselect, then the key, after the keyword.
        m_swallowed.insert(code);
        unselect();
        hideBubble();
        if (m_keyboard.ensure()) {
            m_keyboard.key(code, true);
            m_keyboard.key(code, false);
        }
        return true;
    }

private:

private:
    TextInputV3Interface *textInput() const
    {
        SeatInterface *seat = waylandServer()->seat();
        TextInputV3Interface *ti = seat ? seat->textInputV3() : nullptr;
        return ti && ti->isEnabled() ? ti : nullptr;
    }
    // The focused text box reports what's in it (most apps; not all).
    bool fieldReports() const
    {
        return m_reports && textInput();
    }
    // The text before the cursor in the focused text box, if it says, there's
    // nothing selected, and it isn't a password.
    std::optional<QString> fieldBefore() const
    {
        TextInputV3Interface *ti = textInput();
        if (!ti || !m_reports || ti->contentPurpose() == TextInputContentPurpose::Password)
            return std::nullopt;
        const qint32 cursor = ti->surroundingTextCursorPosition();
        if (cursor < 0 || cursor != ti->surroundingTextSelectionAnchor())
            return std::nullopt;
        return QString::fromUtf8(ti->surroundingText().toUtf8().left(cursor));   // a byte offset
    }

    // The text cursor, on the desktop, if the focused app says where it is.
    QRectF caret() const
    {
        SeatInterface *seat = waylandServer()->seat();
        if (!seat)
            return {};
        QPointer<SurfaceInterface> surface;
        QRectF rect;
        if (auto *ti = seat->textInputV3(); ti && ti->isEnabled()) {
            surface = ti->surface();
            rect = QRectF(ti->cursorRectangle());
        } else if (auto *ti2 = seat->textInputV2(); ti2 && ti2->isEnabled()) {
            surface = ti2->surface();
            rect = QRectF(ti2->cursorRectangle());
        }
        if (!surface || rect.isNull())
            return {};
        Window *window = waylandServer()->findWindow(surface->mainSurface());
        if (!window)
            return {};
        // Some web pages (their editors, in Firefox or Chrome) report a text
        // cursor that isn't one: a whole box's height, or outside the window.
        // Taken as unknown: the bubble goes under the pointer (2026-12-30).
        if (rect.height() > 80 || rect.width() > 40)
            return {};
        const QRectF on = rect.translated(QRectF(window->bufferGeometry()).topLeft());
        if (!QRectF(window->frameGeometry()).adjusted(-1, -1, 1, 1).contains(on.center()))
            return {};
        return on;
    }

    void update()
    {
        const auto match = m_matcher.current();
        if (!match) {
            hideBubble();
            return;
        }
        const bool same = m_offer && m_offer->from == match->from;
        m_offer = match;
        // The cursor before the keyword's first character.
        const qsizetype first = m_carets.size() - match->from.size();
        m_wordStart = first >= 0 ? m_carets.at(first) : QRectF();
        if (!same || !m_shown)
            showBubble();
    }

    void showBubble()
    {
        QRectF end = caret();
        QRectF start = m_wordStart;
        if (start.isNull() || end.isNull() || std::abs(start.top() - end.top()) > 2 || end.left() < start.left())
            start = end;   // unknown, or wrapped to a new line: no highlight
        QPointF at;
        qreal height = 16;
        if (!end.isNull()) {
            at = start.topLeft();
            height = end.height();
        } else {
            // The app doesn't say where its cursor is: under the pointer.
            at = effects->cursorPos() + QPointF(0, 4);
            height = 16;
        }
        if (start == end && !end.isNull() && m_offer) {
            // Where the keyword starts isn't known: about half a line per letter.
            start = end.translated(-end.height() * 0.5 * m_offer->from.size(), 0);
            start.setLeft(std::max(start.left(), end.left() - 400));
        }
        const qreal width = end.isNull() ? 0 : end.left() - start.left();
        LogicalOutput *output = workspace()->outputAt(at);
        QJsonObject where{
            {QStringLiteral("output"), output ? output->name() : QString()},
            {QStringLiteral("x"), at.x()},
            {QStringLiteral("y"), at.y()},
            {QStringLiteral("width"), width},   // (where the bubble's text lines up; the app highlights)
            {QStringLiteral("height"), height},
            {QStringLiteral("text"), m_offer->to},
            {QStringLiteral("dark"), darkMode()},
        };
        // Roughly where the bubble lands, so a click on it isn't taken as a click away.
        m_bubbleArea = QRectF(at.x() - 20, at.y() + height - 4, 340, 40);
        auto call = QDBusMessage::createMethodCall(bubbleService, bubblePath, bubbleInterface, QStringLiteral("Show"));
        call << QString::fromUtf8(QJsonDocument(where).toJson(QJsonDocument::Compact));
        QDBusConnection::sessionBus().asyncCall(call);
        m_shown = true;
    }

    void hideBubble()
    {
        m_offer.reset();
        if (!m_shown)
            return;
        m_shown = false;
        auto call = QDBusMessage::createMethodCall(bubbleService, bubblePath, bubbleInterface, QStringLiteral("Hide"));
        QDBusConnection::sessionBus().asyncCall(call);
    }

    // Forget what was typed (a click, a cursor key, another window).
    void forget()
    {
        stopSelecting();   // (a click unselects by itself)
        m_matcher.reset();
        m_carets.clear();
        hideBubble();
    }

    static bool darkMode()
    {
        const KConfigGroup general(KSharedConfig::openConfig(QStringLiteral("kdeglobals")), QStringLiteral("KDE"));
        return general.readEntry("LookAndFeelPackage", QString()).contains(QLatin1String("dark"), Qt::CaseInsensitive);
    }

    // A list kept in mangoosrc (before 2026-12-30) moves to its own file,
    // repaired if QSettings had taken its quotes out.
    void moveOldList()
    {
        KConfigGroup group(m_config, QStringLiteral("TextReplacements"));
        if (group.hasKey("Items"))
            return;
        auto old = KSharedConfig::openConfig(QStringLiteral("mangoosrc"), KConfig::SimpleConfig);
        KConfigGroup oldGroup(old, QStringLiteral("TextReplacements"));
        if (!oldGroup.exists())
            return;
        const QString text = oldGroup.readEntry("Items", QString());
        MangoTextReplace::Items items = MangoTextReplace::itemsFromJson(text);
        if (items.isEmpty())
            items = MangoTextReplace::itemsFromMangled(text);
        group.writeEntry("Items", MangoTextReplace::itemsToJson(items), KConfig::Notify);
        group.writeEntry("Enabled", oldGroup.readEntry("Enabled", true), KConfig::Notify);
        if (!m_config->sync())
            return;
        oldGroup.deleteGroup();
        old->sync();
    }

    void readConfig()
    {
        m_config->reparseConfiguration();
        const KConfigGroup group(m_config, QStringLiteral("TextReplacements"));
        m_enabled = group.readEntry("Enabled", true);
        m_matcher.setItems(MangoTextReplace::itemsFromJson(group.readEntry("Items", QString())));
        m_carets.clear();
        if (!m_enabled)
            cancel();
        // The keyboard is made ahead of time: KWin takes a moment to add a
        // new one, and keys typed before that are lost.
        else if (!m_matcher.isEmpty() && m_keyboard.ensure())
            QTimer::singleShot(1500, this, [this] { m_keyboard.takeFresh(); });   // added by now
    }

    // Typing waits until every key is let go, so a held Shift doesn't change it.
    void startTyping()
    {
        m_waiting = false;
        if (!m_keyboard.ensure()) {
            m_strokes.clear();
            return;
        }
        m_typing = true;
        m_next = 0;
        if (m_keyboard.takeFresh())   // only if it couldn't be made ahead of time
            QTimer::singleShot(1500, this, [this] { if (m_typing) m_ticker.start(); });
        else
            m_ticker.start();
    }

    void tick()
    {
        if (m_next >= m_strokes.size()) {
            m_ticker.stop();
            m_typing = false;
            m_strokes.clear();
            if (m_selecting) {
                m_selecting = false;
                m_selected = true;
            }
            return;
        }
        Stroke s = m_strokes.at(m_next++);
        // Caps Lock turns a letter's case: ask for the other one.
        Xkb *xkb = input()->keyboard()->xkb();
        if (xkb && xkb->state() && m_keymap.letterKeys.contains(s.key)
            && xkb_state_mod_name_is_active(xkb->state(), XKB_MOD_NAME_CAPS, XKB_STATE_MODS_LOCKED) > 0) {
            s.shift = !s.shift;
        }
        m_keyboard.stroke(s);
    }

    void cancel()
    {
        m_selecting = false;
        m_selected = false;
        m_ticker.stop();
        m_typing = false;
        m_waiting = false;
        m_strokes.clear();
        forget();
    }

    KSharedConfigPtr m_config;
    KConfigWatcher::Ptr m_watcher;
    bool m_enabled = true;
    Matcher m_matcher;
    QList<QRectF> m_carets;   // the text cursor before each character kept
    std::optional<MangoTextReplace::Match> m_offer;   // the keyword the bubble offers
    QRectF m_wordStart;
    QRectF m_bubbleArea;
    QList<QMetaObject::Connection> m_tiConnections;
    QHash<qsizetype, QRectF> m_caretAt;   // the text cursor at each place in the text box
    bool m_reports = false;               // the focused text box says what's in it
    QString m_dismissedAt;                // the text when the bubble was dismissed
    bool m_shown = false;
    Keymap m_keymap;
    QSet<int> m_held;   // keys down right now
    QList<Stroke> m_strokes;
    qsizetype m_next = 0;
    bool m_waiting = false;
    bool m_typing = false;
    bool m_selecting = false;   // selecting the keyword (Shift+Left…)
    bool m_selected = false;    // the keyword is selected in the text box
    QByteArray m_selText;       // the box's text when the keyword was selected
    qint32 m_selStart = -1;     // the keyword in it (bytes)
    qint32 m_selEnd = -1;
    QSet<int> m_swallowed;      // keys taken while it was: their release too
    SelectionFilter m_filter{this};
    QTimer m_ticker;
    VirtualKeyboard m_keyboard;
};

bool SelectionFilter::keyboardKey(KeyboardKeyEvent *event)
{
    return m_effect->filterKey(event);
}

KWIN_EFFECT_FACTORY_SUPPORTED(TextReplaceEffect, "metadata.json", return TextReplaceEffect::supported();)

} // namespace KWin

#include "textreplace.moc"
