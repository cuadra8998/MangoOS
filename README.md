# MangoOS

**The mac look, better gaming.**

<img width="1918" height="1200" alt="Screenshot_20261205_144700" src="https://github.com/user-attachments/assets/b708a1ac-faa7-4cf9-9032-e61a8f22be99" />

MangoOS is [Bazzite](https://bazzite.gg) with the
[macOS Tahoe Liquid KDE](https://github.com/lestercorderomurillo/macos-tahoe-liquid-kde)
shell built in: the Liquid Glass dock, menu bar, Launchpad, Control Center,
glass effects and macOS-style apps, on top of everything Bazzite gives you for
gaming.

> **Status: experimental.** Built and tested on one machine. Keep your previous
> Bazzite deployment around (it stays in the boot menu after rebasing) so you
> can always boot back.

## Download

MangoOS is published as a bootable container image on the GitHub Container
Registry. A new build comes out every day, on top of the latest Bazzite:

| Image | For |
| --- | --- |
| **[ghcr.io/cuadra8998/mangoos](https://github.com/cuadra8998/MangoOS/pkgs/container/mangoos)** | AMD / Intel graphics (built on `bazzite`) |
| **[ghcr.io/cuadra8998/mangoos-nvidia](https://github.com/cuadra8998/MangoOS/pkgs/container/mangoos-nvidia)** | NVIDIA RTX / GTX 16xx and newer (built on `bazzite-nvidia-open`) |

If your Bazzite install is `bazzite-nvidia-open`, use `mangoos-nvidia`:
the plain image has no NVIDIA driver.

| Tag | What it is |
| --- | --- |
| `latest` | The newest build. Use this to keep getting updates. |
| `YYYYMMDD` (e.g. `20261130`) | A fixed snapshot of that day's build. Use this to pin a version. |

All tags are listed on the
[package page](https://github.com/cuadra8998/MangoOS/pkgs/container/mangoos).
You don't download a file: you switch an existing Bazzite install over to the
image with `rpm-ostree` (see [Install](#install)). To pin a snapshot instead of
following `latest`:

```bash
rpm-ostree rebase ostree-unverified-registry:ghcr.io/cuadra8998/mangoos:20261130
```

## Why a custom image?

Bazzite is an image-based ("atomic") Fedora: `/usr` is read-only and every
update replaces it. The Tahoe installer expects a regular distro where it can
`dnf install` its dependencies and copy its compiled dock, menu and KWin
effects into `/usr`, so it cannot run on stock Bazzite.

MangoOS moves those system parts into the image itself:

| Where | What |
| --- | --- |
| **Image** (`Containerfile`, `build/`) | Tahoe's build and runtime packages, plus its compiled system components: Liquid dock and widgets, global menu, acrylic glass and rounded-corner KWin effects, Kvantum engine. |
| **Your desktop** (`desktop-install.sh`) | The regular Tahoe installer for everything per-user: layout, themes, icons, fonts, Firefox, GTK, wallpapers. |

Both sides use the same pinned Tahoe commit (`TAHOE_COMMIT` in the
`Containerfile`).

## Install

1. **Rebase** to MangoOS and reboot:

   ```bash
   rpm-ostree rebase ostree-unverified-registry:ghcr.io/cuadra8998/mangoos:latest
   systemctl reboot
   ```

   With an NVIDIA card, use `mangoos-nvidia` instead:

   ```bash
   rpm-ostree rebase ostree-unverified-registry:ghcr.io/cuadra8998/mangoos-nvidia:latest
   systemctl reboot
   ```

2. **Run the desktop part** (it asks for your password once to unlock `/usr`
   temporarily, then opens the Tahoe installer; choose **Express**):

   ```bash
   mangoos-desktop-install
   ```

3. **Reboot** once the installer finishes.

### Going back

Pick the previous deployment in the boot menu, or rebase back to stock Bazzite:

```bash
rpm-ostree rebase ostree-image-signed:docker://ghcr.io/ublue-os/bazzite:stable
```

For NVIDIA, use `bazzite-nvidia-open:stable` instead of `bazzite:stable`.

## Building locally

```bash
podman build -t localhost/mangoos:latest .
# NVIDIA: add --build-arg BASE_IMAGE=ghcr.io/ublue-os/bazzite-nvidia-open:stable
podman save --format oci-archive -o mangoos.ociarchive localhost/mangoos:latest
rpm-ostree rebase ostree-unverified-image:oci-archive:$PWD/mangoos.ociarchive
```

## Updates

GitHub Actions rebuilds the image every day from the latest Bazzite
(`.github/workflows/build.yml`), so `rpm-ostree upgrade` / Bazzite's
automatic updates keep working once you are rebased onto the published image.

To move to a newer Tahoe release, bump `TAHOE_COMMIT` in the `Containerfile`,
then rerun `desktop-install.sh` after updating.

## Credits

- [Bazzite](https://github.com/ublue-os/bazzite) by Universal Blue
- [macOS Tahoe Liquid KDE](https://github.com/lestercorderomurillo/macos-tahoe-liquid-kde)
  by Lester Cordero Murillo (GPL-3.0); MangoOS only builds and packages it.

MangoOS is an unofficial fan project, not affiliated with Apple, Universal
Blue or the Tahoe Liquid KDE project.
