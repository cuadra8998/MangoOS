#!/usr/bin/bash
# SPDX-License-Identifier: GPL-3.0-or-later
# Makes MangoOS's installer ISO on this computer (for Ventoy, or any USB
# writer): the USB stick boots into MangoOS Recovery, installs MangoOS from
# the copy it carries (no network needed), and the installed computer then
# starts Setup and the desktop.
#
#   sudo iso/make-iso.sh [IMAGE]     IMAGE: ghcr.io/cuadra8998/mangoos:latest
#                                    (or mangoos-nvidia) by default
#
# Needs root (podman and Titanoboa mount images) and about 50 GB free in
# /var/tmp. The ISO ends up in iso/output/, with its SHA-256 next to it.
set -euo pipefail

IMAGE="${1:-ghcr.io/cuadra8998/mangoos:latest}"
HERE="$(cd "$(dirname "$(realpath "$0")")" && pwd)"
WORK="${MANGOOS_ISO_WORK:-/var/tmp/mangoos-iso}"
OUT="${MANGOOS_ISO_OUT:-$HERE/output}"
LIVE=localhost/mangoos-live:latest

if [[ $EUID -ne 0 ]]; then
    echo "make-iso.sh: run it with sudo" >&2
    exit 1
fi
mkdir -p "$WORK" "$OUT"

echo "==> 1/4 Getting $IMAGE"
podman pull "$IMAGE"

echo "==> 2/4 Copying it for the USB stick to install from"
rm -rf "$WORK/ctx"
mkdir -p "$WORK/ctx"
cp -a "$HERE/Containerfile" "$HERE/live" "$WORK/ctx/"
cp "$HERE/../apps/setup-assistant/system/mangoos-install-helper" "$WORK/ctx/live/"
skopeo copy "containers-storage:$IMAGE" "oci:$WORK/ctx/payload:mangoos"

echo "==> 3/4 Building the USB stick's system (MangoOS + Recovery)"
podman build --cap-add sys_admin --security-opt label=disable \
    --build-arg BASE_IMAGE="$IMAGE" -t "$LIVE" "$WORK/ctx"
rm -rf "$WORK/ctx"

echo "==> 4/4 Making the ISO (Titanoboa; compressing takes a while)"
rm -rf "$WORK/out"
mkdir -p "$WORK/out"
podman run --rm --cap-add sys_admin --security-opt label=disable \
    -v "$HERE/titanoboa/build_iso.sh:/src/build_iso.sh:ro" \
    --mount type=image,source="$LIVE",dst=/rootfs \
    -v "$WORK/out:/output" \
    quay.io/fedora/fedora:latest /src/build_iso.sh

variant=$(basename "${IMAGE%%:*}")
suffix=""
if [[ $variant == *nvidia* ]]; then suffix="-nvidia"; fi
name="MangoOS-$(date -u +%Y%m%d)${suffix}-x86_64.iso"
mv "$WORK/out/"*.iso "$OUT/$name"
rm -rf "$WORK/out"
(cd "$OUT" && sha256sum "$name" > "$name.sha256")
if [[ -n "${SUDO_UID:-}" ]]; then
    chown "$SUDO_UID:$SUDO_GID" "$OUT" "$OUT/$name" "$OUT/$name.sha256"
fi
echo "==> Done: $OUT/$name"
ls -lh "$OUT/$name"
