# MangoOS: at login, tell the password popup's login rules whether FingerID
# may allow changes (FingerID & Password, ~/.config/mangoosrc [FingerID]
# Admin=). They can't read the home folder, so it's a marker in the runtime
# folder, which starts empty at every boot.
if [ -n "$XDG_RUNTIME_DIR" ]; then
    if awk '/^\[/ { inside = ($0 == "[FingerID]"); next } inside && $0 == "Admin=false" { found = 1 } END { exit !found }' \
           "${XDG_CONFIG_HOME:-$HOME/.config}/mangoosrc" 2>/dev/null; then
        : > "$XDG_RUNTIME_DIR/mangoos-fingerid-admin-off"
    else
        rm -f "$XDG_RUNTIME_DIR/mangoos-fingerid-admin-off"
    fi
fi

# And whether FingerID can be used at all: a fingerprint reader, with at least
# one of this person's fingers saved (2026-12-30). Without it the lock screen
# says "Enter Password" alone, shows no fingerprint, and the login rules go
# straight to the password (mangoos-fingerid-check). An image file, so the
# lock screen (which can only load pictures) can tell it's there. System
# Settings > FingerID & Password makes it again when fingers are added or
# deleted.
if [ -n "$XDG_RUNTIME_DIR" ]; then
    if timeout 4 fprintd-list "$USER" 2>/dev/null | grep -q '^ - #'; then
        printf '<svg xmlns="http://www.w3.org/2000/svg" width="1" height="1"/>\n' \
            > "$XDG_RUNTIME_DIR/mangoos-fingerid-ready.svg"
    else
        rm -f "$XDG_RUNTIME_DIR/mangoos-fingerid-ready.svg"
    fi
fi
