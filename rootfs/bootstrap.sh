#!/bin/sh
# SPDX-License-Identifier: MIT
# rootfs/bootstrap.sh — build a atikOS rootfs from Void repo using XBPS.
#
# XBPS не е package в Debian, затова използваме официален Void контейнер
# като host tool. Инсталираните пакети отиват в bind-mounted rootfs dir,
# която после може да се tar-не или превърне в live squashfs.
#
# Usage:
#   ./rootfs/bootstrap.sh [OUTPUT_DIR]
#
# Env:
#   VOID_IMAGE       Docker image
#                    default: ghcr.io/void-linux/void-glibc:latest
#   VOID_REPO        XBPS repo URL
#                    default: https://repo-default.voidlinux.org/current
#   INCLUDE_DESKTOP  ако е set → включва graphics.list
#   INCLUDE_DEV      ако е set → включва dev.list
#
# Notes:
#   - Това създава чист rootfs.
#   - За повторяем build е препоръчително VOID_IMAGE да бъде pinned.
#   - build/rootfs се преизгражда от нулата, ако FORCE_REBUILD=1.
#   - XBPS package authenticity/integrity остава отговорност на Void XBPS.

set -eu

REPO_ROOT="$(cd "$(dirname "$0")/.." && pwd)"

OUT="${1:-$REPO_ROOT/build/rootfs}"

VOID_IMAGE="${VOID_IMAGE:-ghcr.io/void-linux/void-glibc:latest}"
VOID_REPO="${VOID_REPO:-https://repo-default.voidlinux.org/current}"

FORCE_REBUILD="${FORCE_REBUILD:-0}"

PKG_DIR="$REPO_ROOT/packages/base"

log() {
    printf '[bootstrap] %s\n' "$*"
}

die() {
    printf '[bootstrap] ERROR: %s\n' "$*" >&2
    exit 1
}

# ---------------------------------------------------------------------------
# Preflight
# ---------------------------------------------------------------------------

command -v docker >/dev/null ||
    die "docker required"

[ -d "$PKG_DIR" ] ||
    die "missing package directory: $PKG_DIR"

[ -f "$PKG_DIR/bootstrap.list" ] ||
    die "missing $PKG_DIR/bootstrap.list"

[ -f "$PKG_DIR/runtime.list" ] ||
    die "missing $PKG_DIR/runtime.list"

if [ "$FORCE_REBUILD" = "1" ] && [ -d "$OUT" ]; then
    log "FORCE_REBUILD=1 — removing existing rootfs: $OUT"
    rm -rf "$OUT"
fi

mkdir -p "$OUT"

# ---------------------------------------------------------------------------
# Resolve package lists
# ---------------------------------------------------------------------------

resolve() {
    list="$1"

    [ -f "$list" ] || return 0

    sed -E \
        's/#.*//; s/[[:space:]]+$//; /^$/d' \
        "$list"
}

BOOTSTRAP_PKGS="$(resolve "$PKG_DIR/bootstrap.list" | tr '\n' ' ')"
RUNTIME_PKGS="$(resolve "$PKG_DIR/runtime.list" | tr '\n' ' ')"
PORT_MAKO=0
PORT_DEV_PKGS=""
if [ -f "$REPO_ROOT/build/ports/catalog.json" ]; then
    RUNTIME_PKGS="$RUNTIME_PKGS $(resolve "$REPO_ROOT/ports/runtime.list" | tr '\n' ' ')"
    for binary in "$REPO_ROOT"/build/ports/mako-*/bin/mako; do
        if [ -x "$binary" ]; then
            PORT_MAKO=1
            break
        fi
    done
    for package in htop tmux; do
        for binary in "$REPO_ROOT"/build/ports/"$package"-*/bin/"$package"; do
            if [ -x "$binary" ]; then
                PORT_DEV_PKGS="$PORT_DEV_PKGS $package"
                break
            fi
        done
    done
fi

DESKTOP_PKGS=""
DEV_PKGS=""

if [ -n "${INCLUDE_DESKTOP:-}" ]; then
    DESKTOP_PKGS="$(resolve "$PKG_DIR/graphics.list")"
    if [ "$PORT_MAKO" = 1 ]; then
        DESKTOP_PKGS="$(printf '%s\n' "$DESKTOP_PKGS" | sed '/^mako$/d')"
    fi
    DESKTOP_PKGS="$(printf '%s\n' "$DESKTOP_PKGS" | tr '\n' ' ')"
fi

if [ -n "${INCLUDE_DEV:-}" ]; then
    DEV_PKGS="$(resolve "$PKG_DIR/dev.list")"
    for package in $PORT_DEV_PKGS; do
        DEV_PKGS="$(printf '%s\n' "$DEV_PKGS" | sed "/^$package\$/d")"
    done
    DEV_PKGS="$(printf '%s\n' "$DEV_PKGS" | tr '\n' ' ')"
fi

[ -n "$BOOTSTRAP_PKGS" ] ||
    die "bootstrap package list is empty"

[ -n "$RUNTIME_PKGS" ] ||
    die "runtime package list is empty"

log "output:   $OUT"
log "image:    $VOID_IMAGE"
log "repo:     $VOID_REPO"

log "packages:"
log "  bootstrap: $(echo "$BOOTSTRAP_PKGS" | wc -w)"
log "  runtime:   $(echo "$RUNTIME_PKGS" | wc -w)"
log "  desktop:   $(echo "$DESKTOP_PKGS" | wc -w)"
log "  dev:       $(echo "$DEV_PKGS" | wc -w)"

# nwg-drawer is not in the official Void repositories yet. Build its atikOS
# XBPS template into a persistent local repository. Its package archive and
# the xbps-src/Go caches survive rootfs rebuilds.
LOCAL_REPO="$REPO_ROOT/build/nwg-drawer-repo"
mkdir -p "$REPO_ROOT/build" "$LOCAL_REPO"
trap 'exit 1' HUP INT TERM

if [ -n "${INCLUDE_DESKTOP:-}" ]; then
    log "building atikOS-local nwg-drawer package"
    VOID_IMAGE="$VOID_IMAGE" VOID_REPO="$VOID_REPO" \
        sh "$REPO_ROOT/packages/build-nwg-drawer-repo.sh" "$LOCAL_REPO"
fi

# ---------------------------------------------------------------------------
# Phase 1: bootstrap chroot
# ---------------------------------------------------------------------------

log "phase 1: XBPS bootstrap into $OUT"

docker run --rm --privileged \
    -v "$OUT:/rootfs" \
    -v "$LOCAL_REPO:/atikos-nwg-drawer-repo:ro" \
    -e XBPS_ARCH=x86_64 \
    -e VOID_REPO="$VOID_REPO" \
    -e INCLUDE_DESKTOP="${INCLUDE_DESKTOP:-}" \
    -e PORT_MAKO="$PORT_MAKO" \
    -e PORT_DEV_PKGS="$PORT_DEV_PKGS" \
    "$VOID_IMAGE" \
    sh -c "
        set -eu

        echo '[bootstrap/container] syncing XBPS metadata'

        xbps-install -S -y

        echo '[bootstrap/container] preparing target keys'

        mkdir -p /rootfs/var/db/xbps/keys

        cp -n \
            /var/db/xbps/keys/*.plist \
            /rootfs/var/db/xbps/keys/ \
            2>/dev/null || true

        echo '[bootstrap/container] installing atikOS package set'

        set -- -Sy -R \"\$VOID_REPO\"
        if [ -n \"\$INCLUDE_DESKTOP\" ]; then
            set -- \"\$@\" -R /atikos-nwg-drawer-repo
        fi

        xbps-install \"\$@\" \
            -r /rootfs \
            $BOOTSTRAP_PKGS \
            $RUNTIME_PKGS \
            $DESKTOP_PKGS \
            $DEV_PKGS

        if [ \"\$PORT_MAKO\" = 1 ] && xbps-query -r /rootfs mako >/dev/null 2>&1; then
            echo '[bootstrap/container] switching mako to the atikOS port'
            xbps-remove -r /rootfs -y mako
        fi

        for package in \$PORT_DEV_PKGS; do
            if xbps-query -r /rootfs \"\$package\" >/dev/null 2>&1; then
                echo \"[bootstrap/container] switching \$package to the atikOS port\"
                xbps-remove -r /rootfs -y \"\$package\"
            fi
        done

        echo '[bootstrap/container] configuring en_US.UTF-8 locale'

        mkdir -p /rootfs/etc/default
        printf '%s\\n' 'en_US.UTF-8 UTF-8' > /rootfs/etc/default/libc-locales
        printf '%s\\n' 'LANG=en_US.UTF-8' 'LC_COLLATE=C' > /rootfs/etc/locale.conf
        xbps-reconfigure -r /rootfs -f glibc-locales
    "

# ---------------------------------------------------------------------------
# Phase 2: strip bootstrap-only packages + trim
# ---------------------------------------------------------------------------

log "phase 2: strip bootstrap-only packages"

docker run --rm --privileged \
    -v "$OUT:/rootfs" \
    "$VOID_IMAGE" \
    sh -c '
        set -eu

        echo "[bootstrap/container] removing bootstrap-only packages"

        # NOTE: do NOT pass -R here. -R recursively removes orphaned
        # dependencies, and base-files (owner of /etc/passwd with the root
        # entry) gets dragged along because XBPS classifies it as
        # auto-installed via base-voidstrap, even if it is also present in
        # runtime.list. Removing just the meta-package is enough.
        xbps-remove \
            -r /rootfs \
            -y \
            base-voidstrap \
            2>/dev/null || true

        echo "[bootstrap/container] trimming documentation"

        rm -rf \
            /rootfs/usr/share/man \
            /rootfs/usr/share/doc \
            /rootfs/usr/share/info

        echo "[bootstrap/container] clearing XBPS cache"

        rm -rf /rootfs/var/cache/xbps
    '

# ---------------------------------------------------------------------------
# Phase 3: atikOS rebrand
# ---------------------------------------------------------------------------

log "phase 3: atikOS rebrand"

if [ "$(id -u)" -eq 0 ]; then
    "$REPO_ROOT/rootfs/rebrand.sh" "$OUT"
else
    sudo "$REPO_ROOT/rootfs/rebrand.sh" "$OUT"
fi

# ---------------------------------------------------------------------------
# Phase 4: Build metadata
# ---------------------------------------------------------------------------

log "phase 4: build metadata"

mkdir -p "$OUT/usr/share/atikos"

{
    printf 'VOID_IMAGE=%s\n' "$VOID_IMAGE"
    printf 'VOID_REPO=%s\n' "$VOID_REPO"
    printf 'INCLUDE_DESKTOP=%s\n' "${INCLUDE_DESKTOP:-0}"
    printf 'INCLUDE_DEV=%s\n' "${INCLUDE_DEV:-0}"
    printf 'BUILD_TIME=%s\n' "$(date -u '+%Y-%m-%dT%H:%M:%SZ')"
} > "$OUT/usr/share/atikos/rootfs-build"

log "rootfs bootstrap complete: $OUT"
