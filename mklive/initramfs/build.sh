#!/bin/sh
# SPDX-License-Identifier: MIT
# mklive/initramfs/build.sh — сглобява atikOS live initramfs.
#
# Usage: ./mklive/initramfs/build.sh [ROOTFS] [OUT] [KERNEL_RELEASE] [LIVE_MANIFEST]
#   ROOTFS: source rootfs (за busybox, kernel modules)  default: build/rootfs
#   INCLUDE_CRYPTSETUP=1: include installed-root LUKS support
#   OUT:    output CPIO gz file                          default: build/initramfs.img
#
# Strategy: минимален busybox-based initramfs. Взима busybox от rootfs-а
# (Void package `busybox`), + kernel modules за необходимите fs/hw.

set -eu

REPO_ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
ROOTFS="${1:-$REPO_ROOT/build/rootfs}"
OUT="${2:-$REPO_ROOT/build/initramfs.img}"
KERNEL_RELEASE="${3:-}"
LIVE_MANIFEST="${4:-}"
STAGING="$(mktemp -d)"
trap 'rm -rf "$STAGING"' EXIT

log() { printf '[initramfs] %s\n' "$*"; }

[ -d "$ROOTFS" ] || { echo "not a directory: $ROOTFS" >&2; exit 1; }

# ---------- 1. Directory skeleton ----------
log "creating staging tree: $STAGING"
# POSIX sh: без brace expansion (dash не го поддържа); явно изброяване.
for d in bin sbin etc proc sys dev run newroot \
         live-source live-lower live-upper live-work \
         lib lib64 usr/bin usr/sbin usr/lib usr/lib64; do
    mkdir -p "$STAGING/$d"
done

# ---------- 2. Busybox (multi-call) ----------
BB_SRC=""
for cand in "$ROOTFS/usr/bin/busybox" "$ROOTFS/bin/busybox" "$ROOTFS/usr/sbin/busybox"; do
    [ -x "$cand" ] && BB_SRC="$cand" && break
done
[ -n "$BB_SRC" ] || { echo "busybox not found in $ROOTFS (install 'busybox' package)" >&2; exit 1; }

log "installing busybox from $BB_SRC"
cp "$BB_SRC" "$STAGING/bin/busybox"

# Applet symlinks (essential subset за live init)
for applet in sh ls cat cp mv rm mkdir mount umount modprobe insmod \
              blkid switch_root sleep printf grep sed awk cut tr \
              mknod chroot exec test true false env dd findfs sha256sum stty; do
    ln -sf busybox "$STAGING/bin/$applet"
done

# ---------- 3. Dynamic libs busybox needs ----------
# Void busybox е dynamically linked към glibc. Копираме ld-linux + libc.
log "copying dynamic linker + libc"
LOADER_NAME=ld-linux-x86-64.so.2
if [ -x "$ROOTFS/usr/lib/$LOADER_NAME" ]; then
    install -m 0755 "$ROOTFS/usr/lib/$LOADER_NAME" "$STAGING/lib64/$LOADER_NAME"
elif [ -x "$ROOTFS/lib64/$LOADER_NAME" ]; then
    install -m 0755 "$ROOTFS/lib64/$LOADER_NAME" "$STAGING/lib64/$LOADER_NAME"
else
    printf '[initramfs] missing glibc loader: %s\n' "$LOADER_NAME" >&2
    exit 1
fi

for lib in \
    usr/lib/libc.so.6 \
    usr/lib64/libc.so.6 \
    usr/lib/libresolv.so.2 \
    usr/lib64/libresolv.so.2 \
    usr/lib/libm.so.6 \
    usr/lib64/libm.so.6; do
    src="$ROOTFS/$lib"
    if [ -e "$src" ]; then
        # Resolve symlinks and copy real target
        real="$(readlink -f "$src")"
        dest_dir="$STAGING/$(dirname "$lib")"
        mkdir -p "$dest_dir"
        cp -a "$real" "$dest_dir/"
        # Ако source-ът е symlink, копирай и него за да работи lookup-ът
        if [ -L "$src" ]; then
            cp -a "$src" "$dest_dir/"
        fi
    fi
done

if [ "${INCLUDE_CRYPTSETUP:-0}" = 1 ]; then
    log "including cryptsetup for installed root"
    ROOTFS="$(cd "$ROOTFS" && pwd)"
    CRYPTSETUP="$ROOTFS/usr/bin/cryptsetup"
    LOADER="$ROOTFS/usr/lib/ld-linux-x86-64.so.2"
    install -m 0755 "$CRYPTSETUP" "$STAGING/sbin/cryptsetup"
    libraries=$(LC_ALL=C "$LOADER" --inhibit-cache --library-path "$ROOTFS/usr/lib" \
        --list "$CRYPTSETUP")
    printf '%s\n' "$libraries" | awk '/=>/ {
        sub(/^.*=> /, "")
        sub(/ \(0x[0-9a-f]+\)$/, "")
        print
    }' |
        while IFS= read -r library; do
            case "$library" in
                "$ROOTFS"/usr/lib/*) cp -L "$library" "$STAGING/usr/lib/" ;;
                *) echo "cryptsetup dependency outside rootfs: $library" >&2; exit 1 ;;
            esac
        done
fi

# ---------- 4. Kernel modules ----------
KMOD_DIR=""
if [ -n "$KERNEL_RELEASE" ]; then
    KMOD_DIR="$ROOTFS/lib/modules/$KERNEL_RELEASE"
    [ -d "$KMOD_DIR" ] || { echo "missing kernel modules: $KMOD_DIR" >&2; exit 1; }
elif [ -d "$ROOTFS/lib/modules" ]; then
    KMOD_DIR="$(find "$ROOTFS/lib/modules" -maxdepth 1 -mindepth 1 -type d | head -1)"
fi
if [ "${INCLUDE_CRYPTSETUP:-0}" = 1 ]; then
    [ -n "$KMOD_DIR" ] || { echo "LUKS initramfs requires a kernel module tree" >&2; exit 1; }
    if ! grep -Fxq 'kernel/drivers/md/dm-crypt.ko' "$KMOD_DIR/modules.builtin" 2>/dev/null &&
        ! find "$KMOD_DIR/kernel/drivers/md" -maxdepth 1 -name 'dm-crypt.ko*' 2>/dev/null | grep -q .
    then
        echo "dm-crypt is missing from $KMOD_DIR" >&2
        exit 1
    fi
fi
if [ -n "$KMOD_DIR" ] && [ -d "$KMOD_DIR" ]; then
    KVER="$(basename "$KMOD_DIR")"
    log "including kernel modules from $KVER"
    mkdir -p "$STAGING/lib/modules/$KVER"
    # Копираме минимум: fs modules + USB + storage — всичко като =y би било по-добре,
    # но държим safety net за случай че някой fragment мине на =m.
    for subdir in \
        kernel/fs \
        kernel/crypto \
        kernel/drivers/md \
        kernel/drivers/usb \
        kernel/drivers/block \
        kernel/drivers/ata \
        kernel/drivers/nvme \
        kernel/drivers/virtio \
        kernel/drivers/scsi; do
        if [ -d "$KMOD_DIR/$subdir" ]; then
            mkdir -p "$STAGING/lib/modules/$KVER/$subdir"
            cp -a "$KMOD_DIR/$subdir/." "$STAGING/lib/modules/$KVER/$subdir/" 2>/dev/null || true
        fi
    done
    # modules.dep + friends
    for f in modules.dep modules.alias modules.builtin modules.order modules.symbols; do
        [ -f "$KMOD_DIR/$f" ] && cp "$KMOD_DIR/$f" "$STAGING/lib/modules/$KVER/"
    done
fi

# ---------- 5. Init script ----------
log "installing /init"
install -m 0755 "$REPO_ROOT/mklive/initramfs/init" "$STAGING/init"
if [ -n "$LIVE_MANIFEST" ]; then
    install -m 0644 "$LIVE_MANIFEST" "$STAGING/etc/atikos-live.sha256"
    install -m 0644 "$REPO_ROOT/mklive/initramfs/udisks-live.rules" "$STAGING/etc/udisks-live.rules"
fi

# ---------- 6. Пакетиране: cpio + gzip ----------
log "packing → $OUT"
mkdir -p "$(dirname "$OUT")"
(cd "$STAGING" && find . -print0 | cpio --null -o --format=newc 2>/dev/null | gzip -9) > "$OUT"

log "done: $OUT ($(du -h "$OUT" | cut -f1))"
