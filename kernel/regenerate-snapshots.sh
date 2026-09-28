#!/bin/sh
# SPDX-License-Identifier: MIT
# regenerate-snapshots.sh — builds each profile, copies resolved .config
# into kernel/config/snapshots/<KVER>-<RTVER>/bgos-<profile>.config
#
# Env: KVER, RTVER (same defaults as build.sh)

set -eu

KVER="${KVER:-6.12.111}"
RTVER="${RTVER:-rt21}"

REPO_ROOT="$(cd "$(dirname "$0")/.." && pwd)"
PROFILES_DIR="$REPO_ROOT/kernel/config/fragments/profiles"
SNAP_DIR="$REPO_ROOT/kernel/config/snapshots/${KVER}-${RTVER}"
BUILD_KDIR="${WORKDIR:-$REPO_ROOT/build}/linux-${KVER}"

mkdir -p "$SNAP_DIR"

for pf in "$PROFILES_DIR"/*.config; do
    p="$(basename "$pf" .config)"
    echo "[snapshot] regenerating profile: $p"
    # Use SKIP_MODULES to avoid full rebuild; we only need .config.
    SKIP_MODULES=1 "$REPO_ROOT/kernel/build.sh" -p "$p" -k "$KVER" -r "$RTVER" >/dev/null
    cp "$BUILD_KDIR/.config" "$SNAP_DIR/bgos-$p.config"
    echo "[snapshot] wrote $SNAP_DIR/bgos-$p.config"
done

echo "[snapshot] done"
