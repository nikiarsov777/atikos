#!/bin/bash

log() {
    printf '[mkimage] %s\n' "$*"
}

set -eu
# BGOS full M3 rebuild + boot pipeline.
# Kernel rebuild е ЗАДЪЛЖИТЕЛЕН при промени в kernel/config/fragments/*.
log "./kernel/build.sh -p qemu"
./kernel/build.sh -p qemu

log "sudo rm -rf build/rootfs"
sudo rm -rf build/rootfs

log "sudo INCLUDE_DESKTOP=1 ./rootfs/bootstrap.sh"
sudo INCLUDE_DESKTOP=1 ./rootfs/bootstrap.sh

log "sudo ./kernel/install-kernel.sh build/rootfs"
sudo ./kernel/install-kernel.sh build/rootfs

log "sudo ./rootfs/rebrand.sh build/rootfs"
sudo ./rootfs/rebrand.sh build/rootfs

log "sudo ./rootfs/mkimage.sh"
sudo ./rootfs/mkimage.sh

log "./rootfs/qemu-boot-gui.sh"
./rootfs/qemu-boot-gui.sh

