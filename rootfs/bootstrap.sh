#!/bin/sh
# SPDX-License-Identifier: MIT
# rootfs/bootstrap.sh — build a BGOS rootfs from Void repo using XBPS.
#
# XBPS не е package в Debian, затова използваме официален Void контейнер
# като host tool. Инсталираните пакети отиват в bind-mounted rootfs дир,
# която после може да се tar-не или превърне в live squashfs.
#
# Usage:
#   ./rootfs/bootstrap.sh [OUTPUT_DIR]
#
# Env:
#   VOID_IMAGE       docker image (default: ghcr.io/void-linux/void-glibc:latest)
#   VOID_REPO        XBPS repo URL (default: https://repo-default.voidlinux.org/current)
#   INCLUDE_DESKTOP  ако е set → включва graphics.list
#   INCLUDE_DEV      ако е set → включва dev.list

set -eu

REPO_ROOT="$(cd "$(dirname "$0")/.." && pwd)"
OUT="${1:-$REPO_ROOT/build/rootfs}"
VOID_IMAGE="${VOID_IMAGE:-ghcr.io/void-linux/void-glibc:latest}"
VOID_REPO="${VOID_REPO:-https://repo-default.voidlinux.org/current}"
PKG_DIR="$REPO_ROOT/packages/base"

log() { printf '[bootstrap] %s\n' "$*"; }

command -v docker >/dev/null || { echo "docker required" >&2; exit 1; }
[ -d "$PKG_DIR" ]     || { echo "missing $PKG_DIR" >&2; exit 1; }

mkdir -p "$OUT"

# Резолвиране на package lists → плоски списъци
resolve() {
    list="$1"
    [ -f "$list" ] || return 0
    sed -E 's/#.*//; s/[[:space:]]+$//; /^$/d' "$list"
}

BOOTSTRAP_PKGS=$(resolve "$PKG_DIR/bootstrap.list" | tr '\n' ' ')
RUNTIME_PKGS=$(resolve "$PKG_DIR/runtime.list" | tr '\n' ' ')
DESKTOP_PKGS=""
DEV_PKGS=""
[ -n "${INCLUDE_DESKTOP:-}" ] && DESKTOP_PKGS=$(resolve "$PKG_DIR/graphics.list" | tr '\n' ' ')
[ -n "${INCLUDE_DEV:-}" ]     && DEV_PKGS=$(resolve "$PKG_DIR/dev.list" | tr '\n' ' ')

log "output:   $OUT"
log "image:    $VOID_IMAGE"
log "repo:     $VOID_REPO"
log "packages: bootstrap($(echo $BOOTSTRAP_PKGS | wc -w))  runtime($(echo $RUNTIME_PKGS | wc -w))  desktop($(echo $DESKTOP_PKGS | wc -w))  dev($(echo $DEV_PKGS | wc -w))"

# --- Phase 1: bootstrap chroot ---
log "phase 1: XBPS bootstrap into $OUT"
docker run --rm --privileged \
    -v "$OUT:/rootfs" \
    -e XBPS_ARCH=x86_64 \
    "$VOID_IMAGE" \
    sh -c "
        set -eu
        # Sync host XBPS metadata first
        xbps-install -S -y
        # Pre-seed target keys so xbps doesn't prompt for pubkey import (non-TTY)
        mkdir -p /rootfs/var/db/xbps/keys
        cp -n /var/db/xbps/keys/*.plist /rootfs/var/db/xbps/keys/ 2>/dev/null || true
        xbps-install -Sy -R '$VOID_REPO' -r /rootfs $BOOTSTRAP_PKGS $RUNTIME_PKGS $DESKTOP_PKGS $DEV_PKGS
    "

# --- Phase 2: strip bootstrap-only + trim ---
log "phase 2: strip bootstrap-only packages"
docker run --rm --privileged \
    -v "$OUT:/rootfs" \
    "$VOID_IMAGE" \
    sh -c "
        set -eu
        xbps-remove -r /rootfs -R -y base-voidstrap 2>/dev/null || true
        # Ръчна trim: docs/man (spare отпечатъка)
        rm -rf /rootfs/usr/share/man /rootfs/usr/share/doc /rootfs/usr/share/info
        # Cache cleanup
        rm -rf /rootfs/var/cache/xbps
    "

# --- Phase 3: rebrand + BGOS overlays ---
# Rootfs е root-owned след docker phases → rebrand.sh иска sudo за да
# може да пише в /etc/passwd, /etc/sv/*, /etc/shadow.
log "phase 3: BGOS rebrand (sudo)"
if [ "$(id -u)" -eq 0 ]; then
    "$REPO_ROOT/rootfs/rebrand.sh" "$OUT"
else
    sudo "$REPO_ROOT/rootfs/rebrand.sh" "$OUT"
fi

log "done. rootfs: $OUT"
log "size: $(du -sh "$OUT" 2>/dev/null | cut -f1)"
