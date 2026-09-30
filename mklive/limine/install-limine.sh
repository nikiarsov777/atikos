#!/bin/sh
# SPDX-License-Identifier: MIT
# mklive/limine/install-limine.sh — stage Limine binaries в ISO tree.
#
# Usage: ./mklive/limine/install-limine.sh <ROOTFS> <ISO_TREE>
#
# Взима Limine binaries от rootfs (Void `limine` package) и ги
# копира в подходящите места на ISO tree-то.

set -eu

ROOTFS="${1:?rootfs required}"
ISO_TREE="${2:?iso tree required}"
REPO_ROOT="$(cd "$(dirname "$0")/../.." && pwd)"

log() { printf '[limine] %s\n' "$*"; }

# Void's limine package инсталира в /usr/share/limine/
LIMINE_SRC="$ROOTFS/usr/share/limine"
[ -d "$LIMINE_SRC" ] || { echo "Limine not found in rootfs at $LIMINE_SRC" >&2; exit 1; }

# --- Boot/limine/ (BIOS + UEFI stage files) ---
mkdir -p "$ISO_TREE/boot/limine"
for f in limine-bios.sys limine-bios-cd.bin limine-uefi-cd.bin; do
    src="$LIMINE_SRC/$f"
    if [ -f "$src" ]; then
        cp "$src" "$ISO_TREE/boot/limine/"
        log "  + $f"
    else
        log "  ! missing $f (may break BIOS/UEFI boot)"
    fi
done

# --- Config ---
cp "$REPO_ROOT/mklive/limine/limine.conf" "$ISO_TREE/boot/limine/limine.conf"
log "  + limine.conf"

# --- UEFI: EFI/BOOT/BOOTX64.EFI ---
mkdir -p "$ISO_TREE/EFI/BOOT"
if [ -f "$LIMINE_SRC/BOOTX64.EFI" ]; then
    cp "$LIMINE_SRC/BOOTX64.EFI" "$ISO_TREE/EFI/BOOT/BOOTX64.EFI"
    log "  + EFI/BOOT/BOOTX64.EFI"
else
    log "  ! missing BOOTX64.EFI (UEFI boot ще fail-не)"
fi

log "Limine staged в $ISO_TREE"
