#!/bin/sh
# SPDX-License-Identifier: MIT
# verify-snapshots.sh — regenerate config for each profile and diff against
# committed snapshot. Exit 1 on drift. Used in CI to catch fragment edits
# that were not re-snapshotted.

set -eu

KVER="${KVER:-6.12.111}"
RTVER="${RTVER:-rt21}"

REPO_ROOT="$(cd "$(dirname "$0")/.." && pwd)"
PROFILES_DIR="$REPO_ROOT/kernel/config/fragments/profiles"
SNAP_DIR="$REPO_ROOT/kernel/config/snapshots/${KVER}-${RTVER}"
BUILD_KDIR="${WORKDIR:-$REPO_ROOT/build}/linux-${KVER}"

drift=0
for pf in "$PROFILES_DIR"/*.config; do
    p="$(basename "$pf" .config)"
    snap="$SNAP_DIR/bgos-$p.config"
    [ -f "$snap" ] || { echo "MISSING snapshot: $snap"; drift=1; continue; }

    SKIP_MODULES=1 "$REPO_ROOT/kernel/build.sh" -p "$p" -k "$KVER" -r "$RTVER" >/dev/null

    if diff -q "$BUILD_KDIR/.config" "$snap" >/dev/null 2>&1; then
        echo "OK    $p"
    else
        echo "DRIFT $p"
        diff -u "$snap" "$BUILD_KDIR/.config" | head -40
        drift=1
    fi
done

exit "$drift"
