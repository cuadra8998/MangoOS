#!/usr/bin/env bash
# MultiDrop (github.com/digitaldanis/multidrop, GPL-3.0-or-later): AirDrop,
# Quick Share and LocalSend in one service, and Owly, AirDrop's radio. Finder's AirDrop (Pantry's
# LocalDrop) uses it when it runs; its Python dependencies come from Fedora
# (packages.txt), except segno (QR codes), which Fedora doesn't package.
# Both wheels are pinned by version and SHA-256.
set -euo pipefail
HERE="$(cd "$(dirname "$0")" && pwd)"

MULTIDROP_VERSION=0.3.0
MULTIDROP_SHA256=8cad9781a72b5f9a1e8afd773e43283f23c1d913eaaa81aa5a4b840bc544cd70
SEGNO_SHA256=28c7d081ed0cf935e0411293a465efd4d500704072cdb039778a2ab8736190c7

W=/tmp/multidrop-wheels
mkdir -p "$W"
curl -fsSL -o "$W/multidrop-${MULTIDROP_VERSION}-py3-none-any.whl" \
    "https://github.com/digitaldanis/multidrop/releases/download/v${MULTIDROP_VERSION}/multidrop-${MULTIDROP_VERSION}-py3-none-any.whl"
curl -fsSL -o "$W/segno-1.6.6-py3-none-any.whl" \
    "https://files.pythonhosted.org/packages/d6/02/12c73fd423eb9577b97fc1924966b929eff7074ae6b2e15dd3d30cb9e4ae/segno-1.6.6-py3-none-any.whl"
echo "$MULTIDROP_SHA256  $W/multidrop-${MULTIDROP_VERSION}-py3-none-any.whl" | sha256sum -c -
echo "$SEGNO_SHA256  $W/segno-1.6.6-py3-none-any.whl" | sha256sum -c -
python3 -m pip install --no-deps --no-index --root-user-action=ignore --prefix=/usr "$W"/*.whl
rm -rf "$W"
python3 -c 'import multidrop.daemon, aiohttp, zeroconf, dbus_fast, segno, google.protobuf'
test -x /usr/bin/multidropd

# Owly (github.com/t4t5/owly, MIT): the radio service AirDrop needs, for
# Wi-Fi cards that aren't Apple's. MultiDrop asks it over the system bus; it
# starts only then (D-Bus activation), and only on cards Owly has tested
# (/etc/owly/radio.toml's allow_untested stays off). The person at the
# computer can use it without a password (its polkit rule).
OWLY_VERSION=0.5.0
OWLY_SHA256=819b78a5e1695839503d731c7820f89b9ce0b038183e72485f721cab5a89fbc2
OWLY_RPM="/tmp/owly-${OWLY_VERSION}-1.x86_64.rpm"
curl -fsSL -o "$OWLY_RPM" \
    "https://github.com/t4t5/owly/releases/download/v${OWLY_VERSION}/owly-${OWLY_VERSION}-1.x86_64.rpm"
echo "$OWLY_SHA256  $OWLY_RPM" | sha256sum -c -
dnf5 -y install --setopt=install_weak_deps=False "$OWLY_RPM"
rm -f "$OWLY_RPM"
test -x /usr/libexec/owly/owlyd && test -f /usr/share/dbus-1/system-services/io.github.t4t5.Owly.service

# Started with the desktop for every user.
install -Dm644 /usr/share/mangoos/multidrop/mangoos-multidrop.service \
    /usr/lib/systemd/user/mangoos-multidrop.service
systemctl --global enable mangoos-multidrop.service
