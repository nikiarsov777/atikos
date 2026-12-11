#!/bin/sh
# SPDX-License-Identifier: MIT
# mkimage.sh — build raw ext4 disk image from rootfs dir.
#
# Usage:
#   sudo ./rootfs/mkimage.sh [ROOTFS_DIR] [IMG_PATH] [SIZE]
#
# Defaults:
#   ROOTFS_DIR = build/rootfs
#   IMG_PATH   = build/rootfs.img
#   SIZE       = 2G
#
# Requires:
#   qemu-img
#   mkfs.ext4
#   mount
#   umount
#
# The resulting image is intended for:
#   - QEMU development
#   - early atikOS rootfs testing
#
# This is NOT the atikOS installed-disk layout.
# Installed atikOS will use Btrfs + generations/rollback.

set -eu

REPO_ROOT="$(cd "$(dirname "$0")/.." && pwd)"

ROOTFS="${1:-$REPO_ROOT/build/rootfs}"
IMG="${2:-$REPO_ROOT/build/rootfs.img}"
SIZE="${3:-2G}"

MNT=""

log() {
    printf '[mkimage] %s\n' "$*"
}

die() {
    printf '[mkimage] ERROR: %s\n' "$*" >&2
    exit 1
}

cleanup() {
    if [ -n "$MNT" ] && mountpoint -q "$MNT" 2>/dev/null; then
        log "cleanup: unmounting $MNT"
        umount "$MNT" 2>/dev/null || true
    fi

    if [ -n "$MNT" ] && [ -d "$MNT" ]; then
        rmdir "$MNT" 2>/dev/null || true
    fi
}

trap cleanup EXIT INT TERM

# ---------------------------------------------------------------------------
# Preflight
# ---------------------------------------------------------------------------

[ -d "$ROOTFS" ] ||
    die "not a directory: $ROOTFS"

command -v qemu-img >/dev/null 2>&1 ||
    die "qemu-img required"

command -v mkfs.ext4 >/dev/null 2>&1 ||
    die "mkfs.ext4 required"

command -v mount >/dev/null 2>&1 ||
    die "mount required"

command -v umount >/dev/null 2>&1 ||
    die "umount required"

if [ "$(id -u)" -ne 0 ]; then
    die "must run as root (sudo ./rootfs/mkimage.sh ...)"
fi

# ---------------------------------------------------------------------------
# Rootfs validation
# ---------------------------------------------------------------------------

[ -d "$ROOTFS/etc" ] ||
    die "rootfs missing /etc"

[ -d "$ROOTFS/usr" ] ||
    die "rootfs missing /usr"

[ -f "$ROOTFS/etc/os-release" ] ||
    die "rootfs missing /etc/os-release"

# ---------------------------------------------------------------------------
# Prepare output
# ---------------------------------------------------------------------------

mkdir -p "$(dirname "$IMG")"

log "rootfs: $ROOTFS"
log "image:  $IMG"
log "size:   $SIZE"

log "creating raw image"

rm -f "$IMG"

qemu-img create \
    -f raw \
    "$IMG" \
    "$SIZE" >/dev/null

# ---------------------------------------------------------------------------
# Filesystem
# ---------------------------------------------------------------------------

log "creating ext4 filesystem"

mkfs.ext4 \
    -q \
    -F \
    -L atikOS \
    "$IMG"

# ---------------------------------------------------------------------------
# Mount
# ---------------------------------------------------------------------------

MNT="$(mktemp -d)"

log "mounting → $MNT"

mount \
    -o loop \
    "$IMG" \
    "$MNT"

# ---------------------------------------------------------------------------
# Copy rootfs
# ---------------------------------------------------------------------------

log "copying rootfs (this may take a minute)"

cp -a \
    "$ROOTFS"/. \
    "$MNT"/

# ---------------------------------------------------------------------------
# Basic filesystem validation
# ---------------------------------------------------------------------------

[ -f "$MNT/etc/os-release" ] ||
    die "copied image is missing /etc/os-release"

[ -d "$MNT/usr" ] ||
    die "copied image is missing /usr"

[ -f "$MNT/etc/passwd" ] ||
    die "copied image is missing /etc/passwd"

sync

# ---------------------------------------------------------------------------
# Unmount
# ---------------------------------------------------------------------------

log "unmounting"

umount "$MNT"

rmdir "$MNT"
MNT=""

# ---------------------------------------------------------------------------
# Final report
# ---------------------------------------------------------------------------

log "image filesystem:"
tune2fs -l "$IMG" 2>/dev/null |
    grep -E 'Filesystem volume name|Filesystem UUID|Block count|Block size' ||
    true

log "done: $IMG ($(du -h "$IMG" | cut -f1))"

