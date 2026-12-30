#!/usr/bin/bash
# SPDX-License-Identifier: GPL-3.0-or-later
# MangoOS's USB stick: turns the MangoOS image into the live system the ISO
# boots (run by iso/Containerfile, as root, in the image build). Follows
# Titanoboa's example for Bazzite (https://github.com/ublue-os/titanoboa,
# examples/bazzite), but boots into MangoOS Recovery instead of a desktop
# and carries a copy of MangoOS for Recovery's installer (no network
# needed): /payload is that copy, made by make-iso.sh.
set -exo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
: "${INSTALL_IMAGE:?}"

mkdir -p "$(realpath /root)"

# The USB stick's own tools: live boot, Disk Utility, Firefox (as a package:
# Flatpak apps come on an installed MangoOS's first boot), the ISO's EFI boot.
# MangoOS pins its packages; the USB stick may update what these need.
dnf -y versionlock clear || :
# Firefox needs mozilla-openh264 to match Bazzite's openh264, which comes
# from negativo17's repository (shipped, switched off): switched on for this.
repos=()
[[ -f /etc/yum.repos.d/negativo17-fedora-multimedia.repo ]] && repos=(--enablerepo=fedora-multimedia)
dnf -y install "${repos[@]}" dracut-live grub2-efi-x64-cdboot xorriso isomd5sum partitionmanager firefox

# Boot from the ISO's squashfs.
kernel=$(find /usr/lib/modules -mindepth 1 -maxdepth 1 -type d -printf '%P\n' | head -1)
DRACUT_NO_XATTR=1 dracut -v --force --zstd --reproducible --no-hostonly \
    --add "dmsquash-live dmsquash-live-autooverlay" \
    "/usr/lib/modules/${kernel}/initramfs.img" "${kernel}"

# The copy of MangoOS that Recovery installs: an OCI image folder, kept as
# it is (compressed; nothing to unpack), and the name it installs as, which
# its updates come from (mangoos-install-helper reads both).
mkdir -p /usr/share/mangoos/install-oci
cp -a /payload/. /usr/share/mangoos/install-oci/
echo "${INSTALL_IMAGE}" > /usr/share/mangoos/install-image
# Recovery's installer as in this checkout (it may be newer than the image's).
install -m755 "$HERE/mangoos-install-helper" /usr/libexec/mangoos-install-helper

# Firefox's welcome page in Recovery: how to install, firmware settings,
# troubleshooting (works offline).
install -Dm644 "$HERE/help/index.html" /usr/share/mangoos/recovery-help/index.html

# Recovery's session: its user (no password), logged in at once, every boot.
install -m755 "$HERE/mangoos-recovery-session" /usr/libexec/mangoos-recovery-session
install -m755 "$HERE/mangoos-recovery" /usr/libexec/mangoos-recovery
install -m644 "$HERE/mangoos-recovery.desktop" /usr/share/wayland-sessions/mangoos-recovery.desktop
install -m644 "$HERE/49-mangoos-recovery.rules" /usr/share/polkit-1/rules.d/49-mangoos-recovery.rules
cat > /usr/lib/sysusers.d/mangoos-recovery.conf <<'EOF'
u mangoos-recovery - "MangoOS Recovery" /var/lib/mangoos-recovery /bin/bash
m mangoos-recovery wheel
EOF
cat > /usr/lib/tmpfiles.d/mangoos-recovery.conf <<'EOF'
d /var/lib/mangoos-recovery 0700 mangoos-recovery mangoos-recovery -
EOF
mkdir -p /etc/plasmalogin.conf.d
cat > /etc/plasmalogin.conf.d/95-mangoos-recovery.conf <<'EOF'
# MangoOS's USB stick: straight into Recovery.
[Autologin]
User=mangoos-recovery
Session=mangoos-recovery.desktop
Relogin=true
EOF

# Not on the USB stick: Setup (it would start, as there are no accounts),
# updates, and Bazzite's and Universal Blue's first-boot services.
systemctl mask mangoos-setup-check.service
for s in uupd.timer rpm-ostreed-automatic.timer rpm-ostree-countme.timer rpm-ostree-countme.service \
         bazzite-hardware-setup.service bootloader-update.service ublue-system-setup.service \
         ublue-guest-user.service ublue-os-media-automount.service check-sb-key.service \
         tailscaled.service brew-setup.service brew-update.timer brew-upgrade.timer; do
    systemctl disable "$s" 2>/dev/null || :
done
for s in ublue-flatpak-manager.service ublue-user-setup.service podman-auto-update.timer; do
    systemctl --global disable "$s" 2>/dev/null || :
done

# A live system's / sits on a small tmpfs; bootc needs room in /var/tmp.
rm -rf /var/tmp && mkdir -p /var/tmp
cat > /etc/systemd/system/var-tmp.mount <<'EOF'
[Unit]
Description=Larger tmpfs for /var/tmp on MangoOS's USB stick

[Mount]
What=tmpfs
Where=/var/tmp
Type=tmpfs
Options=size=50%%,nr_inodes=1m

[Install]
WantedBy=local-fs.target
EOF
systemctl enable var-tmp.mount

rm -f /etc/localtime
systemd-firstboot --timezone UTC

# The ISO's EFI boot (Titanoboa looks in /boot/efi) and its menu.
mkdir -p /boot/efi
cp -av /usr/lib/efi/*/*/EFI /boot/efi/
cp -v /boot/efi/EFI/fedora/grubx64.efi /boot/efi/EFI/BOOT/fbx64.efi
mkdir -p /usr/lib/bootc-image-builder
cp "$HERE/iso.yaml" /usr/lib/bootc-image-builder/iso.yaml

dnf clean all
