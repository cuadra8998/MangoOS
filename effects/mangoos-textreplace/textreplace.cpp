// SPDX-License-Identifier: GPL-2.0-or-later
// MangoOS Text Replacements: macOS's Keyboard > Text Replacements, typed.
//
// Type a keyword (System Settings > Keyboard > Text Replacements…) and then a
// space, Return or punctuation, as on macOS, and it's replaced: the keyword is
// erased and the replacement typed out key by key through a virtual keyboard,
// in the keyboard layout in use. Nothing is pasted, so it works in boxes that
// don't allow pasting (remote desktops, some web forms and work apps). The
// switch in that sheet turns it on and off.
//
// The list is mangoosrc [TextReplacements]: Items (JSON, [{replace, with}])
// and Enabled. A keyword counts when it's typed as a word of its own (after
// the start of what's being typed, or a space or punctuation), matched
// exactly, case included (textreplace_logic.h).
//
// KWin sees every key anyway; this keeps only the last few characters typed
// (as many as the longest keyword, plus one), in memory, and forgets them on a
// click, a change of window, a shortcut or a cursor key. Nothing is saved.
//
// Characters the keyboard layout can't type (emoji, for one) are left out:
// a keystroke can only be a key the layout has.
//
// This is an effect only to be loaded the way KWin loads its plugins; it
// draws nothing.
#include "textreplace_logic.h"

#include <effect/effect.h>
#include <effect/effecthandler.h>
#include <core/inputdevice.h>
#include <input.h>
#include <input_event.h>
#include <input_event_spy.h>
#include <keyboard_input.h>
#include <workspace.h>
#include <xkb.h>

#include <KConfigGroup>
#include <KConfigWatcher>
#include <KSharedConfig>

#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QTimer>

#include <fcntl.h>
#include <linux/uinput.h>
#include <sys/ioctl.h>
#include <unistd.h>

#include <cstring>

namespace KWin
{

using MangoTextReplace::Keymap;
using MangoTextReplace::Matcher;
using MangoTextReplace::Stroke;

namespace
{
const char deviceName[] = "MangoOS Text Replacements";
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

private:
    void key(int code, bool down)
    {
        send(EV_KEY, code, down ? 1 : 0);
        send(EV_SYN, SYN_REPORT, 0);
    }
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

class TextReplaceEffect : public Effect, public InputEventSpy
{
    Q_OBJECT
public:
    TextReplaceEffect()
        : m_config(KSharedConfig::openConfig(QStringLiteral("mangoosrc"), KConfig::SimpleConfig))
        , m_watcher(KConfigWatcher::create(m_config))
    {
        connect(m_watcher.data(), &KConfigWatcher::configChanged, this, [this](const KConfigGroup &group) {
            if (group.name() == QLatin1String("TextReplacements"))
                readConfig();
        });
        readConfig();
        input()->installInputEventSpy(this);
        connect(workspace(), &Workspace::windowActivated, this, [this] { m_matcher.reset(); });
        m_ticker.setInterval(charIntervalMs);
        connect(&m_ticker, &QTimer::timeout, this, &TextReplaceEffect::tick);
    }
    ~TextReplaceEffect() override
    {
        input()->uninstallInputEventSpy(this);
    }
    static bool supported()
    {
        return effects->waylandDisplay() != nullptr;
    }
    bool isActive() const override
    {
        return false;
    }

    void pointerButton(PointerButtonEvent *) override
    {
        m_matcher.reset();   // the cursor may have moved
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
        if (!m_enabled || m_matcher.isEmpty())
            return;
        if (m_typing || m_waiting) {   // typed over it: stop
            cancel();
            return;
        }
        if (event->modifiers & (Qt::ControlModifier | Qt::MetaModifier | Qt::AltModifier)) {
            m_matcher.reset();   // a shortcut
            return;
        }
        switch (event->key) {
        case Qt::Key_Backspace:
            m_matcher.backspace();
            return;
        case Qt::Key_Return:
        case Qt::Key_Enter:
            if (auto m = m_matcher.returnPressed())
                queue(*m, QStringLiteral("\n"));
            return;
        case Qt::Key_Left: case Qt::Key_Right: case Qt::Key_Up: case Qt::Key_Down:
        case Qt::Key_Home: case Qt::Key_End: case Qt::Key_PageUp: case Qt::Key_PageDown:
        case Qt::Key_Tab: case Qt::Key_Backtab: case Qt::Key_Escape: case Qt::Key_Delete:
            m_matcher.reset();
            return;
        default:
            break;
        }
        const QString text = event->text;
        if (text.isEmpty() || !text.at(0).isPrint())
            return;
        if (auto m = m_matcher.typed(text))
            queue(*m, text);
    }

private:
    void readConfig()
    {
        m_config->reparseConfiguration();
        const KConfigGroup group(m_config, QStringLiteral("TextReplacements"));
        m_enabled = group.readEntry("Enabled", true);
        QList<std::pair<QString, QString>> items;
        const QJsonArray list = QJsonDocument::fromJson(group.readEntry("Items", QString()).toUtf8()).array();
        for (const QJsonValue &v : list)
            items.append({v[QLatin1String("replace")].toString(), v[QLatin1String("with")].toString()});
        m_matcher.setItems(items);
        if (!m_enabled)
            cancel();
    }

    void queue(const MangoTextReplace::Match &match, const QString &typed)
    {
        Xkb *xkb = input()->keyboard()->xkb();
        m_keymap = Keymap::build(xkb ? xkb->keymap() : nullptr, xkb ? xkb->currentLayout() : 0);
        m_strokes = m_keymap.replace(match, typed);
        m_waiting = true;
        if (m_held.isEmpty())
            startTyping();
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
        if (m_keyboard.takeFresh())
            QTimer::singleShot(400, this, [this] { if (m_typing) m_ticker.start(); });
        else
            m_ticker.start();
    }

    void tick()
    {
        if (m_next >= m_strokes.size()) {
            m_ticker.stop();
            m_typing = false;
            m_strokes.clear();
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
        m_ticker.stop();
        m_typing = false;
        m_waiting = false;
        m_strokes.clear();
        m_matcher.reset();
    }

    KSharedConfigPtr m_config;
    KConfigWatcher::Ptr m_watcher;
    bool m_enabled = true;
    Matcher m_matcher;
    Keymap m_keymap;
    QSet<int> m_held;   // keys down right now
    QList<Stroke> m_strokes;
    qsizetype m_next = 0;
    bool m_waiting = false;
    bool m_typing = false;
    QTimer m_ticker;
    VirtualKeyboard m_keyboard;
};

KWIN_EFFECT_FACTORY_SUPPORTED(TextReplaceEffect, "metadata.json", return TextReplaceEffect::supported();)

} // namespace KWin

#include "textreplace.moc"
