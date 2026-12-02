#!/bin/sh
# SPDX-License-Identifier: MIT
# BGOS RT kernel build script — profile-driven, fragment-merged.
#
# Usage:
#   ./build.sh [-p PROFILE] [-k KVER] [-r RTVER]
#     -p PROFILE   generic | qemu   (default: generic)
#     -k KVER      default 6.12.111
#     -r RTVER     default rt21
#
# Env:
#   WORKDIR      build directory (default: <repo>/build)
#   JOBS         parallel jobs (default: nproc)
#   SKIP_MODULES if set, skip `make modules`

set -eu

# --- Defaults ---
PROFILE="generic"
KVER="6.12.111"
RTVER="rt21"

while getopts "p:k:r:h" opt; do
    case "$opt" in
        p) PROFILE="$OPTARG" ;;
        k) KVER="$OPTARG" ;;
        r) RTVER="$OPTARG" ;;
        h) sed -n '2,15p' "$0"; exit 0 ;;
        *) echo "unknown option" >&2; exit 2 ;;
    esac
done

KMAJOR="$(echo "$KVER" | cut -d. -f1).x"
KMINOR="$(echo "$KVER" | cut -d. -f1-2)"

REPO_ROOT="$(cd "$(dirname "$0")/.." && pwd)"
WORKDIR="${WORKDIR:-$REPO_ROOT/build}"
JOBS="${JOBS:-$(nproc)}"

FRAGMENTS_DIR="$REPO_ROOT/kernel/config/fragments"
PROFILE_FILE="$FRAGMENTS_DIR/profiles/$PROFILE.config"
SNAPSHOT_DIR="$REPO_ROOT/kernel/config/snapshots/${KVER}-${RTVER}"
SNAPSHOT_FILE="$SNAPSHOT_DIR/bgos-$PROFILE.config"

[ -f "$PROFILE_FILE" ] || { echo "profile not found: $PROFILE_FILE" >&2; exit 1; }

log() { printf '[bgos-build] %s\n' "$*"; }

mkdir -p "$WORKDIR"
cd "$WORKDIR"

KTARBALL="linux-${KVER}.tar.xz"
RTPATCH="patch-${KVER}-${RTVER}.patch.xz"

# --- Fetch sources ---
[ -f "$KTARBALL" ] || {
    log "fetching $KTARBALL"
    curl -fLO "https://cdn.kernel.org/pub/linux/kernel/v${KMAJOR}/${KTARBALL}"
}
[ -f "$RTPATCH" ] || {
    log "fetching $RTPATCH"
    curl -fLO "https://cdn.kernel.org/pub/linux/kernel/projects/rt/${KMINOR}/${RTPATCH}"
}

# --- Extract ---
KSRC="linux-${KVER}"
[ -d "$KSRC" ] || {
    log "extracting kernel"
    tar xf "$KTARBALL"
}
cd "$KSRC"

# --- Apply RT patch ---
if [ ! -f .rt-applied ]; then
    log "applying RT patch $RTVER"
    xzcat "../${RTPATCH}" | patch -p1
    touch .rt-applied
fi

# --- Apply BGOS custom patches ---
if [ -d "$REPO_ROOT/kernel/patches" ]; then
    for p in "$REPO_ROOT/kernel/patches"/*.patch; do
        [ -e "$p" ] || continue
        stamp=".patched-$(basename "$p")"
        [ -f "$stamp" ] && continue
        log "applying $(basename "$p")"
        patch -p1 --forward < "$p" && touch "$stamp"
    done
fi

# --- Config: defconfig -> merge fragments -> olddefconfig ---
log "profile: $PROFILE"
log "make defconfig"
make defconfig >/dev/null

# Resolve fragments (skip blank/comment lines)
FRAGS=""
while IFS= read -r line; do
    case "$line" in
        ''|\#*) continue ;;
    esac
    frag="$FRAGMENTS_DIR/$line"
    [ -f "$frag" ] || { echo "fragment missing: $frag" >&2; exit 1; }
    FRAGS="$FRAGS $frag"
done < "$PROFILE_FILE"

log "merging fragments:$FRAGS"
# shellcheck disable=SC2086
./scripts/kconfig/merge_config.sh -m -O . .config $FRAGS >/dev/null

log "make olddefconfig"
make olddefconfig >/dev/null

# --- Assertions ---
REQUIRED="
CONFIG_PREEMPT_RT=y
CONFIG_HIGH_RES_TIMERS=y
CONFIG_NO_HZ_FULL=y
CONFIG_HZ_1000=y
CONFIG_SQUASHFS=y
CONFIG_OVERLAY_FS=y
CONFIG_ISO9660_FS=y
CONFIG_VT=y
CONFIG_VT_CONSOLE=y
CONFIG_FRAMEBUFFER_CONSOLE=y
CONFIG_MAGIC_SYSRQ=y
CONFIG_DRM_SIMPLEDRM=y
"

FORBIDDEN="
CONFIG_DEBUG_INFO
CONFIG_FTRACE
CONFIG_KASAN
"

fail=0
for opt in $REQUIRED; do
    if ! grep -q "^${opt}$" .config; then
        echo "  ASSERTION FAILED: required $opt not set" >&2
        fail=1
    fi
done
for opt in $FORBIDDEN; do
    if grep -q "^${opt}=y$" .config; then
        echo "  ASSERTION FAILED: forbidden ${opt}=y is set" >&2
        fail=1
    fi
done
[ "$fail" -eq 0 ] || { echo "config assertions failed" >&2; exit 1; }
log "config assertions: OK"

# --- Kernel release ---
KERNEL_RELEASE="$(make -s kernelrelease)"
EXPECTED_RELEASE="${KVER}-${RTVER}"

log "kernelrelease: $KERNEL_RELEASE"

case "$KERNEL_RELEASE" in
    "${EXPECTED_RELEASE}"*)
        ;;
    *)
        echo "unexpected kernelrelease: $KERNEL_RELEASE" >&2
        echo "expected: ${EXPECTED_RELEASE}*" >&2
        exit 1
        ;;
esac

# --- Snapshot diff (audit, warn-only) ---
if [ -f "$SNAPSHOT_FILE" ]; then
    if ! diff -q .config "$SNAPSHOT_FILE" >/dev/null 2>&1; then
        log "WARN: .config differs from snapshot $SNAPSHOT_FILE"
        log "      run 'kernel/regenerate-snapshots.sh' to update if intentional"
    else
        log "snapshot match: $SNAPSHOT_FILE"
    fi
else
    log "no snapshot yet at $SNAPSHOT_FILE (run regenerate-snapshots.sh)"
fi

# --- Build ---
log "building bzImage (-j$JOBS)"
make -j"$JOBS" bzImage
if [ -z "${SKIP_MODULES:-}" ]; then
    log "building modules"
    make -j"$JOBS" modules
fi

# --- Report ---
BZ="arch/x86/boot/bzImage"
log "kernel: $(pwd)/$BZ"
log "size: $(du -h "$BZ" | cut -f1)"
if [ -z "${SKIP_MODULES:-}" ]; then
    MODSZ=$(find . -name '*.ko' -exec du -cb {} + 2>/dev/null | tail -1 | cut -f1)
    log "modules total (unstripped): $(numfmt --to=iec --suffix=B "$MODSZ" 2>/dev/null || echo "$MODSZ bytes")"
fi
