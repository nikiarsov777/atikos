#!/bin/sh
# SPDX-License-Identifier: MIT
# mklive/build-iso.sh — BGOS Live ISO builder (orchestrator).
#
# Pipeline:
#   1. Ensure rootfs (INCLUDE_DESKTOP=1) е готов
#   2. Ensure kernel е инсталиран в rootfs
#   3. Inject live-overlay/
#   4. Squashfs
#   5. Initramfs
#   6. Stage ISO tree
#   7. Limine (BIOS + UEFI)
#   8. xorriso → hybrid ISO
#
# Usage: ./mklive/build-iso.sh
#
# Изисква: sudo (за chroot операции + loopback), xorriso, mksquashfs

set -eu

REPO_ROOT="$(cd "$(dirname "$0")/.." && pwd)"
BUILD="$REPO_ROOT/build"
ROOTFS="$BUILD/rootfs"
ISO_TREE="$BUILD/iso-tree"
ISO_OUT="$BUILD/bgos-live.iso"
SQUASHFS="$BUILD/rootfs.squashfs"
INITRAMFS="$BUILD/initramfs.img"

log() { printf '[build-iso] %s\n' "$*"; }
die() { printf '[build-iso] ERROR: %s\n' "$*" >&2; exit 1; }

# --- Preflight ---
command -v xorriso >/dev/null ||
    die "xorriso required (apt install xorriso)"

command -v mksquashfs >/dev/null ||
    die "mksquashfs required (apt install squashfs-tools)"

if [ "$(id -u)" -ne 0 ]; then
    log "not running as root; използвам sudo за root операциите"
    SUDO="sudo"
else
    SUDO=""
fi

# --- 1. Rootfs ---
if [ ! -d "$ROOTFS" ]; then
    log "rootfs missing — пускам bootstrap с INCLUDE_DESKTOP=1"
    INCLUDE_DESKTOP=1 "$REPO_ROOT/rootfs/bootstrap.sh" "$ROOTFS"
else
    log "rootfs exists: $ROOTFS"
fi

# An old or incomplete rootfs directory can exist without the packages needed
# by the live image. Initramfs requires BusyBox; refresh the package set before
# building squashfs so we fail here, rather than producing a broken ISO.
HAS_BUSYBOX=0
for cand in "$ROOTFS/usr/bin/busybox" "$ROOTFS/bin/busybox" "$ROOTFS/usr/sbin/busybox"; do
    if [ -x "$cand" ]; then
        HAS_BUSYBOX=1
        break
    fi
done

if [ "$HAS_BUSYBOX" -eq 0 ]; then
    log "rootfs is missing BusyBox — refreshing packages with INCLUDE_DESKTOP=1"
    INCLUDE_DESKTOP=1 "$REPO_ROOT/rootfs/bootstrap.sh" "$ROOTFS"

    HAS_BUSYBOX=0
    for cand in "$ROOTFS/usr/bin/busybox" "$ROOTFS/bin/busybox" "$ROOTFS/usr/sbin/busybox"; do
        if [ -x "$cand" ]; then
            HAS_BUSYBOX=1
            break
        fi
    done
    [ "$HAS_BUSYBOX" -eq 1 ] ||
        die "rootfs bootstrap finished but BusyBox is still missing; check packages/base/runtime.list and bootstrap output"
fi

# --- 2. Kernel ---
if [ ! -d "$ROOTFS/boot" ] ||
   ! ls "$ROOTFS/boot"/vmlinuz* >/dev/null 2>&1
then
    log "kernel not in rootfs → install-kernel.sh"
    $SUDO "$REPO_ROOT/kernel/install-kernel.sh" "$ROOTFS"
fi

# --- 3. Live overlay ---
log "injecting live-overlay/"

if [ -d "$REPO_ROOT/mklive/live-overlay" ]; then
    $SUDO cp -a "$REPO_ROOT/mklive/live-overlay/." "$ROOTFS/"
fi

# --- 4. Squashfs ---
log "building squashfs → $SQUASHFS"

rm -f "$SQUASHFS"

$SUDO mksquashfs "$ROOTFS" "$SQUASHFS" \
    -comp zstd \
    -Xcompression-level 19 \
    -noappend \
    -no-progress \
    -e boot

log "  squashfs size: $(du -h "$SQUASHFS" | cut -f1)"

# --- 5. Initramfs ---
log "building initramfs"

"$REPO_ROOT/mklive/initramfs/build.sh" \
    "$ROOTFS" \
    "$INITRAMFS"

[ -s "$INITRAMFS" ] ||
    die "initramfs was not created"

# --- 6. Stage ISO tree ---
log "staging ISO tree: $ISO_TREE"

$SUDO rm -rf "$ISO_TREE"

mkdir -p \
    "$ISO_TREE/boot" \
    "$ISO_TREE/live"

# Kernel
KIMG="$(ls "$ROOTFS"/boot/vmlinuz* 2>/dev/null | head -1)"

[ -n "$KIMG" ] ||
    die "no vmlinuz in $ROOTFS/boot/"

log "kernel: $KIMG"

cp "$KIMG" "$ISO_TREE/boot/vmlinuz"

# Initramfs
log "installing initramfs"

cp "$INITRAMFS" \
    "$ISO_TREE/boot/initramfs"

# Squashfs
log "installing rootfs.squashfs"

cp "$SQUASHFS" \
    "$ISO_TREE/live/rootfs.squashfs"

# --- 7. Limine ---
log "installing Limine"

"$REPO_ROOT/mklive/limine/install-limine.sh" \
    "$ROOTFS" \
    "$ISO_TREE"

# Required Limine boot files
[ -f "$ISO_TREE/boot/limine/limine-bios-cd.bin" ] ||
    die "missing Limine BIOS image"

[ -f "$ISO_TREE/boot/limine/limine-uefi-cd.bin" ] ||
    die "missing Limine UEFI image"

# Limine configuration
[ -f "$ISO_TREE/boot/limine/limine.conf" ] ||
    die "missing $ISO_TREE/boot/limine/limine.conf"

log "Limine configuration:"
sed 's/^/[build-iso]   /' "$ISO_TREE/boot/limine/limine.conf"

# --- 8. xorriso: hybrid BIOS + UEFI ISO ---
log "generating ISO → $ISO_OUT"

rm -f "$ISO_OUT"

xorriso -as mkisofs \
    -iso-level 3 \
    -rock \
    -joliet \
    -volid BGOS_LIVE \
    -o "$ISO_OUT" \
    -b boot/limine/limine-bios-cd.bin \
        -no-emul-boot \
        -boot-load-size 4 \
        -boot-info-table \
    --efi-boot boot/limine/limine-uefi-cd.bin \
        -efi-boot-part --efi-boot-image \
        --protective-msdos-label \
    "$ISO_TREE"

[ -s "$ISO_OUT" ] ||
    die "ISO was not created"

log "ISO metadata:"
xorriso -indev "$ISO_OUT" -pvd_info 2>/dev/null |
    grep -E 'Volume id|System id' || true

# Optional: install-mode BIOS boot sector
# Limine hybrid — прави ISO директно bootable като USB image през dd.
if command -v limine >/dev/null 2>&1; then
    log "applying limine bios-install (hybrid USB boot)"

    limine bios-install "$ISO_OUT" 2>/dev/null ||
        log "warn: limine bios-install failed (не критично за CD boot)"

elif [ -x "$ROOTFS/usr/bin/limine" ]; then
    log "using limine from rootfs (host executable)"

    "$ROOTFS/usr/bin/limine" bios-install "$ISO_OUT" 2>/dev/null ||
        log "warn: limine bios-install failed (not critical for CD boot)"
fi

log "DONE: $ISO_OUT ($(du -h "$ISO_OUT" | cut -f1))"
log ""
log "Next:"
log "  sudo dd if=$ISO_OUT of=/dev/sdX bs=4M status=progress conv=fsync"
log "  (замени /dev/sdX с твоята USB stick — ПРОВЕРИ 2 пъти)"
