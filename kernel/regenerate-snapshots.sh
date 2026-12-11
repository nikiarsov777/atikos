#!/bin/sh
# SPDX-License-Identifier: MIT
# regenerate-snapshots.sh — builds each profile, copies resolved .config
# into kernel/config/snapshots/<KVER>-<RTVER>/atikos-<profile>.config
#
# Env: KVER, RTVER (same defaults as build.sh)

set -eu

REPO_ROOT="$(cd "$(dirname "$0")/.." && pwd)"
. "$REPO_ROOT/kernel/version.sh"
KVER="${KVER:-$ATIKOS_KERNEL_VERSION}"
RTVER="${RTVER:-$ATIKOS_RT_VERSION}"

PROFILES_DIR="$REPO_ROOT/kernel/config/fragments/profiles"
SNAP_DIR="$REPO_ROOT/kernel/config/snapshots/${KVER}-${RTVER}"
BUILD_CACHE="${WORKDIR:-$REPO_ROOT/build}"
mkdir -p "$BUILD_CACHE"
BUILD_CACHE="$(cd "$BUILD_CACHE" && pwd)"
SNAPSHOT_WORKDIR=$(mktemp -d "$BUILD_CACHE/.snapshots.XXXXXXXX")
trap 'rm -rf -- "$SNAPSHOT_WORKDIR"' EXIT
trap 'exit 1' HUP INT TERM
BUILD_KDIR="$SNAPSHOT_WORKDIR/linux-${KVER}"

mkdir -p "$SNAP_DIR"

for pf in "$PROFILES_DIR"/*.config; do
    p="$(basename "$pf" .config)"
    echo "[snapshot] regenerating profile: $p"
    WORKDIR="$SNAPSHOT_WORKDIR" KERNEL_DOWNLOAD_DIR="${KERNEL_DOWNLOAD_DIR:-$BUILD_CACHE}" \
        CONFIG_ONLY=1 "$REPO_ROOT/kernel/build.sh" -p "$p" -k "$KVER" -r "$RTVER" >/dev/null
    cp "$BUILD_KDIR/.config" "$SNAP_DIR/atikos-$p.config"
    echo "[snapshot] wrote $SNAP_DIR/atikos-$p.config"
done

echo "[snapshot] done"
