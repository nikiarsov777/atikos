#!/bin/sh
# SPDX-License-Identifier: MIT
# qemu-boot-gui.sh — boot BGOS rootfs.img in QEMU with virtio-gpu (M3+).
#
# За разлика от qemu-boot.sh (nographic, serial console), този вариант
# отваря GTK прозорец с virtio-gpu, keyboard + tablet — нужно за Sway.
#
# Usage: ./rootfs/qemu-boot-gui.sh
# Login: bgos autologin на tty1 → sway стартира автоматично.
#         За root shell → Ctrl-Alt-F2 (tty2), после root (no pw).

set -eu

KVER="${KVER:-6.12.111}"
REPO_ROOT="$(cd "$(dirname "$0")/.." && pwd)"
KIMG="$REPO_ROOT/build/linux-${KVER}/arch/x86/boot/bzImage"
IMG="$REPO_ROOT/build/rootfs.img"

[ -f "$KIMG" ] || { echo "kernel not built: $KIMG" >&2; exit 1; }
[ -f "$IMG" ]  || { echo "rootfs image not built: $IMG (run mkimage.sh)" >&2; exit 1; }

# virtio-gpu-gl + display gtk,gl=on осигурява KMS/DRM в guest-а.
# Ако host няма GTK QEMU support: DISPLAY_OPT="sdl,gl=on"
DISPLAY_OPT="${DISPLAY_OPT:-gtk,gl=on}"

exec qemu-system-x86_64 \
    -m 2G -smp 2 -cpu host -enable-kvm \
    -kernel "$KIMG" \
    -drive file="$IMG",format=raw,if=virtio,snapshot=on \
    -vga none \
    -device virtio-gpu-gl-pci \
    -display "$DISPLAY_OPT" \
    -device virtio-keyboard-pci \
    -device virtio-tablet-pci \
    -device virtio-mouse-pci \
    -append "root=/dev/vda rw preempt=full rootwait" \
    -no-reboot
