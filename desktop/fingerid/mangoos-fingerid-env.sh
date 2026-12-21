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
