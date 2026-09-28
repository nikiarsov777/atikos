#!/bin/sh
# SPDX-License-Identifier: MIT
# install-kernel.sh — install built kernel + modules into a rootfs dir.
#
# Usage: sudo ./kernel/install-kernel.sh <ROOTFS> [KVER] [RTVER]
#
# Изисква sudo, защото rootfs типично е root-owned след XBPS bootstrap.

set -eu

ROOTFS="${1:?rootfs dir required}"
ROOTFS="$(cd "$ROOTFS" && pwd)"   # absolutize (make -C cd-ва в KSRC)
KVER="${2:-6.12.111}"
RTVER="${3:-rt21}"

REPO_ROOT="$(cd "$(dirname "$0")/.." && pwd)"
KSRC="${WORKDIR:-$REPO_ROOT/build}/linux-${KVER}"

[ -d "$ROOTFS" ] || { echo "not a directory: $ROOTFS" >&2; exit 1; }
[ -f "$KSRC/arch/x86/boot/bzImage" ] || { echo "kernel not built at $KSRC" >&2; exit 1; }

log() { printf '[install-kernel] %s\n' "$*"; }

FULLVER="${KVER}-${RTVER}"

# --- bzImage ---
mkdir -p "$ROOTFS/boot"
install -Dm644 "$KSRC/arch/x86/boot/bzImage" "$ROOTFS/boot/vmlinuz-$FULLVER"
install -Dm644 "$KSRC/System.map"            "$ROOTFS/boot/System.map-$FULLVER" 2>/dev/null || true
install -Dm644 "$KSRC/.config"               "$ROOTFS/boot/config-$FULLVER"
log "installed bzImage → $ROOTFS/boot/vmlinuz-$FULLVER"

# --- modules ---
log "installing modules → $ROOTFS/lib/modules/$FULLVER"
make -C "$KSRC" modules_install INSTALL_MOD_PATH="$ROOTFS" 2>&1 | tail -5

# --- depmod ---
if command -v depmod >/dev/null; then
    depmod -a -b "$ROOTFS" "$FULLVER"
    log "depmod OK"
else
    log "WARN: no host depmod; run inside chroot после boot"
fi

log "done. size: $(du -sh "$ROOTFS/lib/modules/$FULLVER" | cut -f1) modules"
