#!/bin/bash
sudo cp /tmp/ttyS0-conf build/rootfs/etc/sv/agetty-ttyS0/conf
sudo ./rootfs/mkimage.sh
sudo ./rootfs/qemu-boot.sh