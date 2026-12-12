#!/bin/sh
# SPDX-License-Identifier: MIT
#
# ports/bootstrap-void-root.sh — populate a user-owned Void root for build-local.
#
# Usage:
#   ./ports/bootstrap-void-root.sh VOID-ROOT [SOURCES-DIR]
#
# Runs XBPS inside the official Void container (same approach as
# rootfs/bootstrap.sh) so the host does not need xbps. Requires docker
# access (add your user to the docker group or run with sudo).
#
# SOURCES-DIR defaults to build/port-local/sources and, if present, provides
# node-v24.22.3-linux-x64.tar.xz which is unpacked into
# build/port-local/work/vscode-node for the vscode recipe.

set -eu

REPO_ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
root=${1:?usage: bootstrap-void-root.sh VOID-ROOT [SOURCES-DIR]}
sources=${2:-$REPO_ROOT/build/port-local/sources}

VOID_IMAGE=${VOID_IMAGE:-ghcr.io/void-linux/void-glibc:latest}
VOID_REPO=${VOID_REPO:-https://repo-default.voidlinux.org/current}

command -v docker >/dev/null 2>&1 || {
    echo "docker required (same dependency as rootfs/bootstrap.sh)" >&2
    exit 1
}

mkdir -p "$root"

printf '[bootstrap-void-root] installing base + dev packages into %s\n' "$root"

docker run --rm --privileged \
    -v "$root:/rootfs" \
    -e XBPS_ARCH=x86_64 \
    -e VOID_REPO="$VOID_REPO" \
    "$VOID_IMAGE" \
    sh -eu -c '
        xbps-install -S -y
        mkdir -p /rootfs/var/db/xbps/keys
        cp -n /var/db/xbps/keys/*.plist /rootfs/var/db/xbps/keys/ 2>/dev/null || true
        xbps-install -Sy -R "$VOID_REPO" -r /rootfs \
            base-minimal \
            base-devel bash git python3 nodejs xz lzip \
            xcb-util-image xcb-util-keysyms xcb-util-cursor xcb-util-wm \
            xcb-util-renderutil nss libXScrnSaver libXtst libva \
            cmake ninja meson pkgconf autoconf automake libtool \
            glib-devel gtk+3-devel gtk4-devel libxkbfile-devel libsecret-devel \
            libxml2-devel mit-krb5-devel ncurses-devel openssl-devel zlib-devel \
            pcre2-devel poppler-devel sqlite-devel libcurl-devel gpgme-devel \
            libnotmuch-devel libetpan-devel gnutls-devel enchant2-devel \
            wayland-devel wayland-protocols basu-devel ffmpeg6-devel \
            alsa-lib-devel pulseaudio-devel taglib-devel fftw-devel \
            boost-devel libnotify-devel scdoc go rust cargo \
            girara-devel json-glib-devel libjpeg-turbo-devel \
            exo-devel libxfce4ui-devel xfconf-devel libexif-devel \
            libgudev-devel libass-devel libplacebo-devel \
            vulkan-loader libdisplay-info-devel libjxl-devel libwebp-devel \
            tiff-devel libheif-devel librsvg-devel libnsbmp-devel \
            libnsgif-devel inih-devel libxkbcommon-devel desktop-file-utils \
            hicolor-icon-theme ca-certificates \
            libcap-devel libseccomp-devel libapparmor-devel libselinux-devel libsepol-devel \
            libslirp-devel pixman-devel python3-packaging libevent-devel
    '

# Make the root user-owned so build-local can bind-mount it read-only and
# still have the invoking user write into bound work paths.
owner=${SUDO_USER:-${USER:-$(id -un)}}
if [ "$(id -u)" -eq 0 ]; then
    chown -R "$owner:" "$root"
else
    printf '[bootstrap-void-root] note: run under sudo if chown of %s is required\n' "$root"
fi

# Prepare the vscode Node toolchain where build-package expects it.
if [ -f "$sources/node-v24.22.3-linux-x64.tar.xz" ]; then
    work="$REPO_ROOT/build/port-local/work/vscode-node"
    if [ ! -x "$work/bin/node" ]; then
        rm -rf -- "$work"
        mkdir -p "$work"
        tar -xJf "$sources/node-v24.22.3-linux-x64.tar.xz" \
            -C "$work" --strip-components=1
    fi
    if [ ! -x "$work/bin/pnpm" ]; then
        PATH="$work/bin:$PATH" npm install -g --prefix "$work" pnpm@12.16.0
    fi
    printf '[bootstrap-void-root] vscode-node ready: %s\n' "$work"
fi

printf '[bootstrap-void-root] done: %s\n' "$root"
