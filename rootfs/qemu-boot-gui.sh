#!/bin/sh
# SPDX-License-Identifier: MIT
# qemu-boot-gui.sh — boot atikOS rootfs.img in QEMU with virtio-gpu.
#
# GUI development boot:
#   - KVM
#   - virtio block
#   - virtio-gpu
#   - GTK display
#   - serial console for debugging
#
# Usage:
#   ./rootfs/qemu-boot-gui.sh
#
# Optional:
#   KVER=6.12.119 ./rootfs/qemu-boot-gui.sh
#   DISPLAY_OPT=sdl,gl=on ./rootfs/qemu-boot-gui.sh

set -eu


REPO_ROOT="$(cd "$(dirname "$0")/.." && pwd)"
. "$REPO_ROOT/kernel/version.sh"
KVER="${KVER:-$ATIKOS_KERNEL_VERSION}"

KIMG="$REPO_ROOT/build/linux-${KVER}/arch/x86/boot/bzImage"
IMG="$REPO_ROOT/build/rootfs.img"

[ -f "$KIMG" ] || {
    echo "kernel not built: $KIMG" >&2
    exit 1
}

[ -f "$IMG" ] || {
    echo "rootfs image not built: $IMG (run mkimage.sh)" >&2
    exit 1
}

command -v qemu-system-x86_64 >/dev/null 2>&1 || {
    echo "qemu-system-x86_64 not found" >&2
    exit 1
}

DISPLAY_OPT="${DISPLAY_OPT:-gtk,gl=on}"

echo "[qemu-gui] kernel: $KIMG"
echo "[qemu-gui] disk:   $IMG"
echo "[qemu-gui] display: $DISPLAY_OPT"

exec qemu-system-x86_64 \
    -enable-kvm \
    -m 2G \
    -smp 2 \
    -cpu host \
    \
    -kernel "$KIMG" \
    \
    -drive file="$IMG",format=raw,if=virtio,snapshot=on \
    \
    -vga none \
    -device virtio-vga-gl \
    -display "$DISPLAY_OPT" \
    \
    -device virtio-keyboard-pci \
    -device virtio-tablet-pci \
    \
    -serial file:/tmp/atikos-qemu-serial.log \
    \
    -append "root=/dev/vda rw rootwait preempt=full console=tty0 console=ttyS0"

