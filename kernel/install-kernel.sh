#!/bin/sh
# SPDX-License-Identifier: MIT
# Install built kernel files and modules into a rootfs.
# Usage: ./kernel/install-kernel.sh <ROOTFS> [KVER] [RTVER]

set -eu

REPO_ROOT="$(cd "$(dirname "$0")/.." && pwd)"
. "$REPO_ROOT/kernel/version.sh"

if [ "${1:-}" = --copy-staged ]; then
    ROOTFS="$(cd "${2:?rootfs required}" && pwd)"
    STAGE="${3:?staging directory required}"
    RELEASE="${4:?kernel release required}"
    case "$RELEASE" in
        ''|*[!0-9a-zA-Z.+_-]*|.|..) exit 1 ;;
    esac
    [ -s "$STAGE/boot/vmlinuz-$RELEASE" ]
    [ -d "$STAGE/lib/modules/$RELEASE/kernel" ]
    install -d "$ROOTFS/boot" "$ROOTFS/lib/modules"
    install -m 0644 "$STAGE/boot/"* "$ROOTFS/boot/"
    rm -rf -- "$ROOTFS/lib/modules/$RELEASE"
    cp -R -- "$STAGE/lib/modules/$RELEASE" "$ROOTFS/lib/modules/"
    if command -v depmod >/dev/null 2>&1; then
        depmod -a -b "$ROOTFS" "$RELEASE"
    else
        printf '%s\n' "Warning: depmod unavailable; module dependency files need to be generated." >&2
    fi
    exit 0
fi

[ "$(id -u)" -ne 0 ] || {
    echo "Run without sudo. Only copying the staged files may need elevation." >&2
    exit 1
}
ROOTFS="$(cd "${1:?rootfs required}" && pwd)"
KVER="${2:-$ATIKOS_KERNEL_VERSION}"
RTVER="${3:-$ATIKOS_RT_VERSION}"
KSRC="${WORKDIR:-$REPO_ROOT/build}/linux-$KVER"
RELEASE="$KVER-$RTVER"
[ "$(make -s -C "$KSRC" kernelrelease)" = "$RELEASE" ] || {
    echo "Kernel release mismatch for $KSRC" >&2
    exit 1
}

STAGE=$(mktemp -d)
trap 'rm -rf -- "$STAGE"' EXIT
trap 'exit 1' HUP INT TERM
install -Dm0644 "$KSRC/arch/x86/boot/bzImage" "$STAGE/boot/vmlinuz-$RELEASE"
install -Dm0644 "$KSRC/.config" "$STAGE/boot/config-$RELEASE"
install -Dm0644 "$KSRC/System.map" "$STAGE/boot/System.map-$RELEASE"
make -C "$KSRC" modules_install INSTALL_MOD_PATH="$STAGE"
rm -f -- "$STAGE/lib/modules/$RELEASE/build" "$STAGE/lib/modules/$RELEASE/source"

can_install_into() {
    destination=$1
    while [ ! -e "$destination" ]; do
        destination=$(dirname -- "$destination")
    done
    [ -d "$destination" ] && [ -O "$destination" ] &&
        [ -w "$destination" ] && [ -x "$destination" ]
}

if can_install_into "$ROOTFS" && can_install_into "$ROOTFS/boot" &&
    can_install_into "$ROOTFS/lib/modules" &&
    can_install_into "$ROOTFS/lib/modules/$RELEASE"; then
    "$0" --copy-staged "$ROOTFS" "$STAGE" "$RELEASE"
else
    sudo "$0" --copy-staged "$ROOTFS" "$STAGE" "$RELEASE"
fi
