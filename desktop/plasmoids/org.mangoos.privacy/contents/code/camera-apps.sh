#!/bin/sh
# MangoOS: names of the apps holding a real camera open (one per line).
# Virtual cameras (OBS's, v4l2loopback) have no hardware driver and don't
# count; PipeWire's own use is seen by the PipeWire monitor instead.
set --
for dev in /sys/class/video4linux/video*; do
    [ -e "$dev/device/driver" ] || continue
    case "$(basename "$(readlink -f "$dev/device/driver")")" in v4l2loopback*) continue ;; esac
    [ $# -eq 0 ] || set -- "$@" -o
    set -- "$@" -lname "/dev/$(basename "$dev")"
done
[ $# -gt 0 ] || exit 0
find /proc/[0-9]*/fd -maxdepth 1 \( "$@" \) 2>/dev/null | cut -d/ -f3 | sort -u |
    while read -r pid; do cat "/proc/$pid/comm" 2>/dev/null; done |
    grep -vxE 'pipewire|wireplumber' | sort -u
