#!/bin/sh
# SPDX-License-Identifier: MIT
# install-kernel.sh — install built BGOS kernel + modules into a rootfs dir.
#
# Usage:
#   sudo ./kernel/install-kernel.sh <ROOTFS> [KVER] [RTVER]
#
# Example:
#   sudo ./kernel/install-kernel.sh build/rootfs 6.12.111 rt21
#
# The kernel is installed as:
#   /boot/vmlinuz-6.12.111-rt21
#   /boot/System.map-6.12.111-rt21
#   /boot/config-6.12.111-rt21
#
# Modules:
#   /lib/modules/6.12.111-rt21/

set -eu

ROOTFS="${1:?rootfs dir required}"
ROOTFS="$(cd "$ROOTFS" && pwd)"

KVER="${2:-6.12.111}"
RTVER="${3:-rt21}"

REPO_ROOT="$(cd "$(dirname "$0")/.." && pwd)"
WORKDIR="${WORKDIR:-$REPO_ROOT/build}"

KSRC="$WORKDIR/linux-${KVER}"
FULLVER="${KVER}-${RTVER}"

log() {
    printf '[install-kernel] %s\n' "$*"
}

die() {
    printf '[install-kernel] ERROR: %s\n' "$*" >&2
    exit 1
}

# ---------------------------------------------------------------------------
# Preflight
# ---------------------------------------------------------------------------

[ -d "$ROOTFS" ] ||
    die "not a directory: $ROOTFS"

[ -d "$KSRC" ] ||
    die "kernel source not found: $KSRC"

[ -f "$KSRC/arch/x86/boot/bzImage" ] ||
    die "kernel not built: $KSRC/arch/x86/boot/bzImage"

[ -f "$KSRC/.config" ] ||
    die "kernel .config missing: $KSRC/.config"

[ -f "$KSRC/System.map" ] ||
    log "WARN: System.map missing"

# ---------------------------------------------------------------------------
# Verify kernel release
# ---------------------------------------------------------------------------

KERNEL_RELEASE="$(
    make -s -C "$KSRC" kernelrelease
)"

log "kernel source: $KSRC"
log "kernelrelease: $KERNEL_RELEASE"
log "expected:     $FULLVER"

if [ "$KERNEL_RELEASE" != "$FULLVER" ]; then
    die "kernelrelease mismatch: got '$KERNEL_RELEASE', expected '$FULLVER'"
fi

# ---------------------------------------------------------------------------
# Install kernel artifacts
# ---------------------------------------------------------------------------

log "installing kernel artifacts"

mkdir -p "$ROOTFS/boot"

install -Dm644 \
    "$KSRC/arch/x86/boot/bzImage" \
    "$ROOTFS/boot/vmlinuz-$FULLVER"

if [ -f "$KSRC/System.map" ]; then
    install -Dm644 \
        "$KSRC/System.map" \
        "$ROOTFS/boot/System.map-$FULLVER"
fi

install -Dm644 \
    "$KSRC/.config" \
    "$ROOTFS/boot/config-$FULLVER"

log "installed:"
log "  $ROOTFS/boot/vmlinuz-$FULLVER"
log "  $ROOTFS/boot/config-$FULLVER"

# ---------------------------------------------------------------------------
# Remove stale module tree for this exact kernel version
# ---------------------------------------------------------------------------

MODROOT="$ROOTFS/lib/modules/$FULLVER"

if [ -d "$MODROOT" ]; then
    log "removing previous module tree: $MODROOT"
    rm -rf "$MODROOT"
fi

# ---------------------------------------------------------------------------
# Install modules
# ---------------------------------------------------------------------------

log "installing modules → $MODROOT"

make -C "$KSRC" \
    modules_install \
    INSTALL_MOD_PATH="$ROOTFS"

[ -d "$MODROOT" ] ||
    die "modules_install did not create $MODROOT"

# ---------------------------------------------------------------------------
# depmod
# ---------------------------------------------------------------------------

if command -v depmod >/dev/null 2>&1; then
    log "running depmod"

    depmod \
        -a \
        -b "$ROOTFS" \
        "$FULLVER"

    log "depmod OK"
else
    log "WARN: host depmod unavailable"
    log "      module dependency metadata will need to be generated later"
fi

# ---------------------------------------------------------------------------
# Verify critical Live ISO modules
# ---------------------------------------------------------------------------

log "checking critical Live ISO modules"

for module in \
    kernel/drivers/block/loop.ko \
    kernel/drivers/usb/storage/usb-storage.ko \
    kernel/drivers/usb/storage/uas.ko
do
    if [ -f "$MODROOT/$module" ]; then
        log "  OK: $module"
    else
        log "  INFO: $module not present (may be built-in)"
    fi
done

# ---------------------------------------------------------------------------
# Final report
# ---------------------------------------------------------------------------

MODSIZE="$(du -sh "$MODROOT" 2>/dev/null | cut -f1)"

log "kernel installed successfully"
log "  version: $FULLVER"
log "  modules: $MODROOT"
log "  size:    $MODSIZE"

