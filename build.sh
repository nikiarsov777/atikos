#!/usr/bin/env bash
set -euo pipefail

REPO_ROOT="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
ROOTFS="$REPO_ROOT/build/rootfs"
ISO_OUT="$REPO_ROOT/build/bgos-live.iso"

cd "$REPO_ROOT"
mkdir -p "$REPO_ROOT/build"
KERNEL_WORKDIR=$(mktemp -d "$REPO_ROOT/build/kernel-release.XXXXXXXX")
trap 'rm -rf -- "$KERNEL_WORKDIR"' EXIT
WORKDIR="$KERNEL_WORKDIR" KERNEL_DOWNLOAD_DIR="$REPO_ROOT/build" \
    "$REPO_ROOT/kernel/build.sh"

printf '[build] removing previous ISO so a failed build cannot leave a stale image\n'
sudo rm -f -- "$ISO_OUT"

BOOTSTRAP_ATTEMPT=1
BOOTSTRAP_MAX_ATTEMPTS="${BOOTSTRAP_MAX_ATTEMPTS:-3}"
BOOTSTRAP_FORCE_REBUILD="${FORCE_REBUILD:-0}"
if [[ ! "$BOOTSTRAP_MAX_ATTEMPTS" =~ ^[1-9][0-9]*$ ]]; then
    printf '[build] ERROR: BOOTSTRAP_MAX_ATTEMPTS must be a positive integer\n' >&2
    exit 2
fi
if [[ -d "$ROOTFS" && ! -f "$ROOTFS/usr/share/bgos/rootfs-build" \
    && "$BOOTSTRAP_FORCE_REBUILD" != 1 ]]; then
    printf '[build] found an incomplete rootfs; resuming it to reuse the XBPS cache\n'
    BOOTSTRAP_FORCE_REBUILD=0
elif [[ -d "$ROOTFS" && "$BOOTSTRAP_FORCE_REBUILD" != 1 ]]; then
    printf '[build] reusing the existing rootfs; set FORCE_REBUILD=1 for a clean rebuild\n'
fi
while (( BOOTSTRAP_ATTEMPT <= BOOTSTRAP_MAX_ATTEMPTS )); do
    printf '[build] building desktop rootfs (attempt %s/%s)\n' \
        "$BOOTSTRAP_ATTEMPT" "$BOOTSTRAP_MAX_ATTEMPTS"

    if (( BOOTSTRAP_ATTEMPT == 1 )) && [[ "$BOOTSTRAP_FORCE_REBUILD" == 1 ]]; then
        if sudo env FORCE_REBUILD=1 INCLUDE_DESKTOP=1 \
            "$REPO_ROOT/rootfs/bootstrap.sh" "$ROOTFS"; then
            break
        fi
    else
        if (( BOOTSTRAP_ATTEMPT > 1 )); then
            printf '[build] retrying with the partial XBPS cache preserved\n'
        fi
        if sudo env INCLUDE_DESKTOP=1 \
            "$REPO_ROOT/rootfs/bootstrap.sh" "$ROOTFS"; then
            break
        fi
    fi

    if (( BOOTSTRAP_ATTEMPT == BOOTSTRAP_MAX_ATTEMPTS )); then
        printf '[build] ERROR: desktop rootfs bootstrap failed after %s attempts\n' \
            "$BOOTSTRAP_MAX_ATTEMPTS" >&2
        exit 1
    fi
    BOOTSTRAP_ATTEMPT=$((BOOTSTRAP_ATTEMPT + 1))
done

printf '[build] installing BGOS kernel into rootfs\n'
WORKDIR="$KERNEL_WORKDIR" "$REPO_ROOT/kernel/install-kernel.sh" "$ROOTFS"

printf '[build] building live ISO\n'
sudo "$REPO_ROOT/mklive/build-iso.sh"

[[ -s "$ISO_OUT" ]] || {
    printf '[build] ERROR: ISO build finished without creating %s\n' "$ISO_OUT" >&2
    exit 1
}

printf '[build] done: %s\n' "$ISO_OUT"
ls -lh -- "$ISO_OUT"
