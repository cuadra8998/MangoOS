# MangoOS: the mac look, better gaming.
# Bazzite + macOS Tahoe Liquid KDE (system components)
#
# Starts from the official Bazzite image and bakes in everything the
# macos-tahoe-liquid-kde installer would normally write into /usr with sudo:
# its build/runtime packages and its compiled components (Liquid dock and
# widgets, global menu, acrylic glass KWin effect, Kvantum engine, rounded
# corners). Its per-user setup ships as defaults for every user (see
# build/new-user-defaults.sh), so nothing has to run on the desktop.
#
# Build:   podman build -t localhost/bazzite-tahoe:latest .
ARG BASE_IMAGE=ghcr.io/ublue-os/bazzite:stable
FROM ${BASE_IMAGE}

# Pinned Tahoe version; keep in sync with the checkout used on the desktop.
ARG TAHOE_REPO=https://github.com/lestercorderomurillo/macos-tahoe-liquid-kde.git
ARG TAHOE_COMMIT=5d0480479afa212e5fe2cf54d0fd65d439ce0503
# MangoOS's own version (the build date, set by CI); shown by rpm-ostree,
# Software Update, Startup Disk and About.
ARG MANGOOS_VERSION=dev

# Deprecated: everything it set up now ships in the image. Kept for now.
COPY desktop-install.sh /usr/bin/mangoos-desktop-install
COPY desktop/ /usr/share/mangoos/
COPY desktop/mangoos-rename-apps.desktop /etc/xdg/autostart/mangoos-rename-apps.desktop
# MangoOS was MacZite: move a user's settings to the new names at login.
COPY desktop/mangoos-migrate.sh /etc/xdg/plasma-workspace/env/mangoos-migrate.sh
COPY build/ /tmp/tahoe-image-build/
COPY effects/ /tmp/tahoe-image-build/effects/
COPY apps/ /tmp/tahoe-image-build/apps/
RUN bash /tmp/tahoe-image-build/build.sh "${TAHOE_REPO}" "${TAHOE_COMMIT}"

# Sanity-check the result as a bootable bootc/ostree image.
RUN bootc container lint

RUN echo "${MANGOOS_VERSION}" > /usr/share/mangoos/version
LABEL org.opencontainers.image.version="${MANGOOS_VERSION}"
LABEL org.opencontainers.image.title="MangoOS" \
      org.opencontainers.image.description="The mac look, better gaming. Bazzite with macOS Tahoe Liquid KDE built in."
