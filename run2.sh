#!/bin/bash
set -eu
# BGOS full M3 rebuild + boot pipeline.
# Kernel rebuild е ЗАДЪЛЖИТЕЛЕН при промени в kernel/config/fragments/*.
./kernel/build.sh -p qemu
sudo rm -rf build/rootfs
sudo INCLUDE_DESKTOP=1 ./rootfs/bootstrap.sh
sudo ./kernel/install-kernel.sh build/rootfs
sudo ./rootfs/rebrand.sh build/rootfs
sudo ./rootfs/mkimage.sh
./rootfs/qemu-boot-gui.sh

