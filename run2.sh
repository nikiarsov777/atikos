#!/bin/bash
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOTFS="$REPO_ROOT/build/rootfs"
FORCE_REBUILD="${FORCE_REBUILD:-0}"

cd "$REPO_ROOT"

log() {
    printf '[mkimage] %s\n' "$*"
}

# Set FORCE_REBUILD=1 to discard and recreate the existing rootfs.
if [[ "$FORCE_REBUILD" == 1 && -e "$ROOTFS" ]]; then
    log "removing existing rootfs: $ROOTFS"
    sudo rm -rf -- "$ROOTFS"
fi

log "building qemu kernel profile"
"$REPO_ROOT/kernel/build.sh" -p qemu

if [[ ! -d "$ROOTFS" ]]; then
    log "building desktop rootfs"
    sudo env INCLUDE_DESKTOP=1 "$REPO_ROOT/rootfs/bootstrap.sh" "$ROOTFS"
else
    log "using existing rootfs: $ROOTFS (set FORCE_REBUILD=1 to recreate it)"
fi

log "applying BGOS defaults and tty1 startup diagnostics"
sudo "$REPO_ROOT/rootfs/rebrand.sh" "$ROOTFS"

log "installing kernel into rootfs"
sudo "$REPO_ROOT/kernel/install-kernel.sh" "$ROOTFS"

log "building rootfs disk image"
sudo "$REPO_ROOT/rootfs/mkimage.sh" "$ROOTFS"

log "booting graphical qemu"
"$REPO_ROOT/rootfs/qemu-boot-gui.sh"

