#!/bin/sh
# SPDX-License-Identifier: MIT
# verify-snapshots.sh — regenerate config for each profile and diff against
# committed snapshot. Exit 1 on drift. Used in CI to catch fragment edits
# that were not re-snapshotted.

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

drift=0
for pf in "$PROFILES_DIR"/*.config; do
    p="$(basename "$pf" .config)"
    snap="$SNAP_DIR/atikos-$p.config"
    [ -f "$snap" ] || { echo "MISSING snapshot: $snap"; drift=1; continue; }

    WORKDIR="$SNAPSHOT_WORKDIR" KERNEL_DOWNLOAD_DIR="${KERNEL_DOWNLOAD_DIR:-$BUILD_CACHE}" \
        CONFIG_ONLY=1 "$REPO_ROOT/kernel/build.sh" -p "$p" -k "$KVER" -r "$RTVER" >/dev/null

    if diff -q "$BUILD_KDIR/.config" "$snap" >/dev/null 2>&1; then
        echo "OK    $p"
    else
        echo "DRIFT $p"
        diff -u "$snap" "$BUILD_KDIR/.config" | head -40
        drift=1
    fi
done

exit "$drift"
