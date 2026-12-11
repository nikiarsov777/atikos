#!/bin/sh
# SPDX-License-Identifier: MIT
# qemu-boot.sh — boot atikOS rootfs.img in QEMU (direct kernel boot).
#
# Usage: ./rootfs/qemu-boot.sh
# Login: root (no password)

set -eu

REPO_ROOT="$(cd "$(dirname "$0")/.." && pwd)"
. "$REPO_ROOT/kernel/version.sh"
KVER="${KVER:-$ATIKOS_KERNEL_VERSION}"
KIMG="$REPO_ROOT/build/linux-${KVER}/arch/x86/boot/bzImage"
IMG="$REPO_ROOT/build/rootfs.img"

[ -f "$KIMG" ] || { echo "kernel not built: $KIMG" >&2; exit 1; }
[ -f "$IMG" ]  || { echo "rootfs image not built: $IMG (run mkimage.sh)" >&2; exit 1; }

exec qemu-system-x86_64 \
    -enable-kvm \
    -m 1G \
    -smp 2 \
    -cpu host \
    -kernel "$KIMG" \
    -drive file="$IMG",format=raw,if=virtio,snapshot=on \
    -append "root=/dev/vda rw rootwait preempt=full console=ttyS0 init=/bin/sh" \
    -serial mon:stdio \
    -display none \
    -no-reboot
