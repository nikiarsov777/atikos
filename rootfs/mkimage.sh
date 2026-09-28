#!/bin/sh
# SPDX-License-Identifier: MIT
# mkimage.sh — build raw ext4 disk image from rootfs dir.
#
# Usage: sudo ./rootfs/mkimage.sh [ROOTFS_DIR] [IMG_PATH] [SIZE]
#   defaults: build/rootfs, build/rootfs.img, 2G
#
# Изисква sudo (loopback mount).

set -eu

REPO_ROOT="$(cd "$(dirname "$0")/.." && pwd)"
ROOTFS="${1:-$REPO_ROOT/build/rootfs}"
IMG="${2:-$REPO_ROOT/build/rootfs.img}"
SIZE="${3:-2G}"

[ -d "$ROOTFS" ] || { echo "not a directory: $ROOTFS" >&2; exit 1; }

log() { printf '[mkimage] %s\n' "$*"; }

log "creating $IMG ($SIZE)"
rm -f "$IMG"
qemu-img create -f raw "$IMG" "$SIZE" >/dev/null
mkfs.ext4 -q -F -L BGOS "$IMG"

MNT="$(mktemp -d)"
log "mounting → $MNT"
mount -o loop "$IMG" "$MNT"

log "copying rootfs (this may take a minute)"
cp -a "$ROOTFS"/. "$MNT"/

sync
umount "$MNT"
rmdir "$MNT"

log "done: $IMG ($(du -h "$IMG" | cut -f1))"
