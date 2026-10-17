#!/usr/bin/env bash
set -euo pipefail

REPO_ROOT="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
ROOTFS="$REPO_ROOT/build/rootfs"
ISO_OUT="$REPO_ROOT/build/bgos-live.iso"

cd "$REPO_ROOT"

printf '[build] removing previous ISO so a failed build cannot leave a stale image\n'
sudo rm -f -- "$ISO_OUT"

printf '[build] rebuilding desktop rootfs\n'
sudo env FORCE_REBUILD=1 INCLUDE_DESKTOP=1 \
    "$REPO_ROOT/rootfs/bootstrap.sh" "$ROOTFS"

printf '[build] installing BGOS kernel into rootfs\n'
sudo "$REPO_ROOT/kernel/install-kernel.sh" "$ROOTFS"

printf '[build] building live ISO\n'
sudo "$REPO_ROOT/mklive/build-iso.sh"

[[ -s "$ISO_OUT" ]] || {
    printf '[build] ERROR: ISO build finished without creating %s\n' "$ISO_OUT" >&2
    exit 1
}

printf '[build] done: %s\n' "$ISO_OUT"
ls -lh -- "$ISO_OUT"
