# SPDX-License-Identifier: MIT
# Shared check for a completed Void rootfs before reuse or ISO packaging.
check_rootfs_boot_layout() (
    rootfs=$1
    for boot_file in bin/sh bin/bash sbin/runit-init lib64/ld-linux-x86-64.so.2; do
        if [ ! -x "$rootfs/$boot_file" ]; then
            printf 'rootfs missing /%s\n' "$boot_file" >&2
            return 1
        fi
    done
    if [ ! -f "$rootfs/etc/fstab" ]; then
        printf 'rootfs missing /etc/fstab\n' >&2
        return 1
    fi
    if [ ! -d "$rootfs/tmp" ] || [ "$(stat -c '%a' "$rootfs/tmp")" != 1777 ]; then
        printf 'rootfs needs /tmp with mode 1777\n' >&2
        return 1
    fi
)
