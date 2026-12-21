#!/usr/bin/env bash
# FingerID: fingerprint unlocking.
#
# Fedora's libfprint has no driver for the Goodix 27c6:533c readers in many
# laptops (Dell XPS 15/17, Precision...); Goodix's own driver plugin does, through
# libfprint's "TOD" build. Both come from the dhodyn/personal Copr; the
# Copr is only used during the build. Readers Fedora's libfprint supports keep
# working: libfprint-tod is libfprint with plugin loading.
set -euo pipefail
HERE="$(cd "$(dirname "$0")" && pwd)"
FEDORA=$(rpm -E %fedora)
REPO=/etc/yum.repos.d/_copr_dhodyn-personal.repo

curl -fsSL --retry 3 -o "$REPO" \
    "https://copr.fedorainfracloud.org/coprs/dhodyn/personal/repo/fedora-${FEDORA}/dhodyn-personal-fedora-${FEDORA}.repo"
dnf5 -y swap --setopt=install_weak_deps=False libfprint libfprint-tod
dnf5 -y install --setopt=install_weak_deps=False libfprint-2-tod1-goodix
rm -f "$REPO"
rpm -q libfprint-tod libfprint-2-tod1-goodix fprintd fprintd-pam

# Which uses of the fingerprint are on (FingerID & Password), and
# "Use Password..." in the password popup.
install -m755 /usr/share/mangoos/fingerid/mangoos-fingerid-check /usr/libexec/mangoos-fingerid-check
install -m644 /usr/share/mangoos/fingerid/polkit-1.pam /etc/pam.d/polkit-1
install -m644 /usr/share/mangoos/fingerid/kde-fingerprint.pam /etc/pam.d/kde-fingerprint
install -Dm644 /usr/share/mangoos/fingerid/mangoos-fingerid-env.sh /etc/xdg/plasma-workspace/env/mangoos-fingerid.sh
