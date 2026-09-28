#!/bin/sh
# SPDX-License-Identifier: MIT
# BGOS RT kernel build script
#
# Fetches Linux stable + PREEMPT_RT patch, applies patches, builds kernel.
#
# Usage: ./build.sh [KVER] [RTVER]
#   KVER  — kernel version (default: 6.12.4)
#   RTVER — RT patch version (default: rt5)

set -eu

KVER="${1:-6.12.111}"
RTVER="${2:-rt21}"
KMAJOR="$(echo "$KVER" | cut -d. -f1).x"

WORKDIR="${WORKDIR:-$(pwd)/build}"
CONFIG="$(dirname "$0")/config-x86_64-rt"
PATCHES_DIR="$(dirname "$0")/patches"

mkdir -p "$WORKDIR"
cd "$WORKDIR"

KTARBALL="linux-${KVER}.tar.xz"
RTPATCH="patch-${KVER}-${RTVER}.patch.xz"

# Fetch sources
[ -f "$KTARBALL" ] || \
    curl -fLO "https://cdn.kernel.org/pub/linux/kernel/v${KMAJOR}/${KTARBALL}"
[ -f "$RTPATCH" ] || \
    curl -fLO "https://cdn.kernel.org/pub/linux/kernel/projects/rt/${KVER%.*}/${RTPATCH}"

# Extract
[ -d "linux-${KVER}" ] || tar xf "$KTARBALL"
cd "linux-${KVER}"

# Apply RT patch
if [ ! -f .rt-applied ]; then
    xzcat "../${RTPATCH}" | patch -p1
    touch .rt-applied
fi

# Apply BGOS custom patches (if any)
if [ -d "$PATCHES_DIR" ]; then
    for p in "$PATCHES_DIR"/*.patch; do
        [ -e "$p" ] || continue
        patch -p1 --forward < "$p" || true
    done
fi

# Config
if [ -f "$CONFIG" ]; then
    cp "$CONFIG" .config
    make olddefconfig
else
    echo "WARN: no config-x86_64-rt found, using defconfig" >&2
    make defconfig
fi

# Build
make -j"$(nproc)" bzImage modules

echo
echo "Kernel built: $(pwd)/arch/x86/boot/bzImage"
echo "Size: $(du -h arch/x86/boot/bzImage | cut -f1)"
