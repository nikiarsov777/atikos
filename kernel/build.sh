#!/bin/sh
# SPDX-License-Identifier: MIT
# atikOS RT kernel build script — profile-driven, fragment-merged.
#
# Usage:
#   ./build.sh [-p PROFILE] [-k KVER] [-r RTVER]
#     -p PROFILE   generic | qemu   (default: generic)
#     -k KVER      default from version.sh
#     -r RTVER     default from version.sh
#
# Env:
#   WORKDIR      build directory (default: <repo>/build)
#   JOBS         parallel make jobs (default: 1)
#   KERNEL_BUILD_VMEM_KIB  virtual memory limit per build process in KiB
#                         (default: 2097152, or 2 GiB)
#   KERNEL_DOWNLOAD_DIR  cache for archives and signatures (default: WORKDIR)
#   CONFIG_ONLY  stop after resolving and checking .config
#   SKIP_MODULES if set, skip `make modules`

set -eu

[ "$(id -u)" -ne 0 ] || { echo "Build the kernel as an unprivileged user." >&2; exit 1; }
REPO_ROOT="$(cd "$(dirname "$0")/.." && pwd)"
. "$REPO_ROOT/kernel/version.sh"

PROFILE="generic"
KVER="$ATIKOS_KERNEL_VERSION"
RTVER="$ATIKOS_RT_VERSION"

while getopts "p:k:r:h" opt; do
    case "$opt" in
        p) PROFILE="$OPTARG" ;;
        k) KVER="$OPTARG" ;;
        r) RTVER="$OPTARG" ;;
        h) sed -n '2,18p' "$0"; exit 0 ;;
        *) echo "unknown option" >&2; exit 2 ;;
    esac
done

KMAJOR="$(echo "$KVER" | cut -d. -f1).x"
KMINOR="$(echo "$KVER" | cut -d. -f1-2)"

WORKDIR="${WORKDIR:-$REPO_ROOT/build}"
JOBS="${JOBS:-1}"
KERNEL_BUILD_VMEM_KIB="${KERNEL_BUILD_VMEM_KIB:-2097152}"

case "$JOBS" in
    ''|0*|*[!0-9]*) echo "JOBS must be a positive integer." >&2; exit 2 ;;
esac
case "$KERNEL_BUILD_VMEM_KIB" in
    ''|0*|*[!0-9]*) echo "KERNEL_BUILD_VMEM_KIB must be a positive integer." >&2; exit 2 ;;
esac

# Preserve a tighter limit inherited from the caller.
current_vmem_limit="$(ulimit -S -v)"
if [ "$current_vmem_limit" = unlimited ] || [ "$KERNEL_BUILD_VMEM_KIB" -lt "$current_vmem_limit" ]; then
    ulimit -S -v "$KERNEL_BUILD_VMEM_KIB"
fi

FRAGMENTS_DIR="$REPO_ROOT/kernel/config/fragments"
PROFILE_FILE="$FRAGMENTS_DIR/profiles/$PROFILE.config"
SNAPSHOT_DIR="$REPO_ROOT/kernel/config/snapshots/${KVER}-${RTVER}"
SNAPSHOT_FILE="$SNAPSHOT_DIR/atikos-$PROFILE.config"

[ -f "$PROFILE_FILE" ] || { echo "profile not found: $PROFILE_FILE" >&2; exit 1; }

command -v gpgv >/dev/null || { echo "gpgv is required to verify Linux release signatures." >&2; exit 1; }

log() { printf '[atikos-build] %s\n' "$*"; }

mkdir -p "$WORKDIR"
WORKDIR="$(cd "$WORKDIR" && pwd)"
cd "$WORKDIR"

KTARBALL="linux-${KVER}.tar.xz"
RTPATCH="patch-${KVER}-${RTVER}.patch.xz"

# Verify both cached and newly downloaded inputs before using them.
DOWNLOAD_DIR="${KERNEL_DOWNLOAD_DIR:-$WORKDIR}"
mkdir -p "$DOWNLOAD_DIR"
DOWNLOAD_DIR="$(cd "$DOWNLOAD_DIR" && pwd)"
VERIFY_DIR=$(mktemp -d "$WORKDIR/.verify-kernel.XXXXXXXX")
trap 'rm -rf -- "$VERIFY_DIR"' EXIT
trap 'exit 1' HUP INT TERM
STABLE_URL="https://cdn.kernel.org/pub/linux/kernel/v${KMAJOR}"
RT_URL="https://cdn.kernel.org/pub/linux/kernel/projects/rt/${KMINOR}"
STABLE_KEYRING="$REPO_ROOT/kernel/keys/linux-stable.gpg"
RT_KEYRING="$REPO_ROOT/kernel/keys/linux-rt.gpg"

fetch() {
    [ -s "$DOWNLOAD_DIR/$1" ] && return 0
    log "fetching $1"
    if ! curl -fsSL --proto '=https' -o "$VERIFY_DIR/$1" "$2/$1"; then
        [ "$#" -eq 3 ] || return 1
        curl -fsSL --proto '=https' -o "$VERIFY_DIR/$1" "$3/$1" || return 1
    fi
    mv -f "$VERIFY_DIR/$1" "$DOWNLOAD_DIR/$1"
}

verify() {
    xz -dc "$DOWNLOAD_DIR/$1" > "$VERIFY_DIR/$2"
    gpgv --keyring "$3" "$DOWNLOAD_DIR/$2.sign" "$VERIFY_DIR/$2"
}

fetch "$KTARBALL" "$STABLE_URL"
fetch "${KTARBALL%.xz}.sign" "$STABLE_URL"
fetch "$RTPATCH" "$RT_URL" "$RT_URL/older"
fetch "${RTPATCH%.xz}.sign" "$RT_URL" "$RT_URL/older"
verify "$KTARBALL" "${KTARBALL%.xz}" "$STABLE_KEYRING"
verify "$RTPATCH" "${RTPATCH%.xz}" "$RT_KEYRING"

KSRC="linux-${KVER}"
INPUTS=$(cd "$VERIFY_DIR" && sha256sum "${KTARBALL%.xz}" "${RTPATCH%.xz}")
if [ -d "$KSRC" ]; then
    [ -f "$KSRC/.atikos-source-inputs" ] &&
        [ "$(cat "$KSRC/.atikos-source-inputs")" = "$INPUTS" ] ||
        { echo "Existing $WORKDIR/$KSRC has different or unverified inputs. Use a clean WORKDIR." >&2; exit 1; }
else
    log "extracting verified kernel and applying RT patch"
    tar -xf "$VERIFY_DIR/${KTARBALL%.xz}" -C "$VERIFY_DIR"
    patch -d "$VERIFY_DIR/$KSRC" -p1 --fuzz=0 < "$VERIFY_DIR/${RTPATCH%.xz}"
    printf '%s\n' "$INPUTS" > "$VERIFY_DIR/$KSRC/.atikos-source-inputs"
    mv -T "$VERIFY_DIR/$KSRC" "$KSRC"
fi
rm -f -- "$VERIFY_DIR/${KTARBALL%.xz}" "$VERIFY_DIR/${RTPATCH%.xz}"
cd "$KSRC"

# --- Apply atikOS custom patches ---
if [ -d "$REPO_ROOT/kernel/patches" ]; then
    for p in "$REPO_ROOT/kernel/patches"/*.patch; do
        [ -e "$p" ] || continue
        stamp=".patched-$(basename "$p")"
        [ -f "$stamp" ] && continue
        log "applying $(basename "$p")"
        patch -p1 --forward --fuzz=0 < "$p"
        touch "$stamp"
    done
fi

# --- Config: defconfig -> merge fragments -> olddefconfig ---
log "profile: $PROFILE"
log "make defconfig"
make -j"$JOBS" defconfig >/dev/null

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
make -j"$JOBS" olddefconfig >/dev/null

# --- Assertions ---
REQUIRED="
CONFIG_PREEMPT_RT=y
CONFIG_HIGH_RES_TIMERS=y
CONFIG_NO_HZ_FULL=y
CONFIG_HZ_1000=y
CONFIG_SQUASHFS=y
CONFIG_OVERLAY_FS=y
CONFIG_FW_LOADER_COMPRESS_ZSTD=y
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
KERNEL_RELEASE="$(make -s -j"$JOBS" kernelrelease)"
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
[ -z "${CONFIG_ONLY:-}" ] || exit 0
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
