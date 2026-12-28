# MangoOS

**The mac look, better gaming.**

<p align="center"><img src=".github/assets/readme-terminal.png" width="640" alt="The MangoOS logo as 16-bit pixel art in a terminal window, beside fastfetch-style system info"></p>

<img width="1920" height="1200" alt="Screenshot_20261227_145924" src="https://github.com/user-attachments/assets/d8ad3220-e747-46cf-b70b-72f3e4d26ca3" />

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
| **Image, as defaults for every user** (`build/new-user-defaults.sh`, `build/free-assets.sh`) | Everything Tahoe's installer used to set up per user: layout, themes, icons, fonts, sounds, wallpapers, Firefox. KDE reads these when a user has no settings of their own, so your own `~/.config` always wins. |
| **First login** (`desktop/mangoos-first-login.sh`, runs once) | The last touches that need your own session: Tahoe's light/dark switcher, Kvantum and GTK, macOS app names, Pantry as the file manager. |

There is no installer to run on the desktop any more.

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

2. **Log in.** That's it: MangoOS is there from the first frame, and the
   first-login step finishes the rest in the background.

> **`mangoos-desktop-install` is deprecated.** Older MangoOS builds needed
> it to run Tahoe's installer on the desktop; everything it did now ships in
> the image. It's still included for now, but you don't need to run it.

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

## Installer ISO

`sudo iso/make-iso.sh` makes MangoOS's installer ISO on your own computer
(about 50 GB free in `/var/tmp` needed) from the published image; add
`ghcr.io/cuadra8998/mangoos-nvidia:latest` for the NVIDIA one. The USB stick
boots into MangoOS Recovery, installs MangoOS from the copy it carries (no
network needed), and the computer then starts Setup and the desktop. The
ISO is made with [Titanoboa](https://github.com/ublue-os/titanoboa)
(Apache-2.0, `iso/titanoboa/`).

## Updates

GitHub Actions rebuilds the image every day from the latest Bazzite
(`.github/workflows/build.yml`), so `rpm-ostree upgrade` / Bazzite's
automatic updates keep working once you are rebased onto the published image.

To move to a newer Tahoe release, bump `TAHOE_COMMIT` in the `Containerfile`.

## Planned

- **Mac apps (coming soon).** Running macOS apps on MangoOS through
  [Darling](https://github.com/darlinghq/darling), the open-source macOS
  compatibility layer for Linux (like Wine is for Windows apps; no Apple
  software needed). Darling's support for windowed apps is still in early
  development, so this will arrive once enough everyday apps run well.

  Until then, an option you can set up yourself:
  [WSML](https://github.com/akitaonrails/WSM-Linux) runs real macOS in a
  virtual machine and shows each Mac app in its own window on the desktop,
  with graphics acceleration. It is early software and heavy (16 GB of RAM
  at least, about 80 GB of disk), it downloads macOS from Apple during setup,
  and Apple's licence only allows macOS on Apple hardware, so whether to use
  it is your call. It isn't part of MangoOS.

## Credits

- [Bazzite](https://github.com/ublue-os/bazzite) by Universal Blue
- [macOS Tahoe Liquid KDE](https://github.com/lestercorderomurillo/macos-tahoe-liquid-kde)
  by Lester Cordero Murillo (GPL-3.0); MangoOS only builds and packages it.
- The "Spirited Away" wallpaper (light and dark) and the menu bar battery
  design (`desktop/branding/menubar/battery-design.png`) are original art by
  MangoOS's author, [cuadra8998](https://github.com/cuadra8998) (GPL-3.0-or-later).

MangoOS is an unofficial fan project, not affiliated with Apple, Universal
Blue or the Tahoe Liquid KDE project.
