#!/bin/sh
# SPDX-License-Identifier: MIT
# mklive/build-iso.sh — atikOS Live ISO builder (orchestrator).
#
# Pipeline:
#   1. Ensure rootfs (INCLUDE_DESKTOP=1) е готов
#   2. Ensure kernel е инсталиран в rootfs
#   3. Inject live-overlay/
#   4. Squashfs
#   5. Initramfs
#   6. Stage ISO tree
#   7. Limine (BIOS + UEFI)
#   8. xorriso → hybrid ISO
#
# Usage: ./mklive/build-iso.sh
#
# Изисква: sudo (за chroot операции + loopback), xorriso, mksquashfs

set -eu

REPO_ROOT="$(cd "$(dirname "$0")/.." && pwd)"
BUILD="$REPO_ROOT/build"
ROOTFS="$BUILD/rootfs"
ISO_TREE="$BUILD/iso-tree"
ISO_OUT="$BUILD/atikos-live.iso"
SQUASHFS="$BUILD/rootfs.squashfs"
INITRAMFS="$BUILD/initramfs.img"
. "$REPO_ROOT/rootfs/boot-layout.sh"

log() { printf '[build-iso] %s\n' "$*"; }
die() { printf '[build-iso] ERROR: %s\n' "$*" >&2; exit 1; }

# --- Preflight ---
command -v xorriso >/dev/null ||
    die "xorriso required (apt install xorriso)"

command -v mksquashfs >/dev/null ||
    die "mksquashfs required (apt install squashfs-tools)"

if [ "$(id -u)" -ne 0 ]; then
    log "not running as root; използвам sudo за root операциите"
    SUDO="sudo"
else
    SUDO=""
fi

# --- 1. Rootfs ---
if [ ! -d "$ROOTFS" ]; then
    log "rootfs missing — пускам bootstrap с INCLUDE_DESKTOP=1"
    INCLUDE_DESKTOP=1 "$REPO_ROOT/rootfs/bootstrap.sh" "$ROOTFS"
else
    log "rootfs exists: $ROOTFS"
fi

# An old or incomplete rootfs directory can exist without the packages needed
# by the live image. Initramfs requires BusyBox; refresh the package set before
# building squashfs so we fail here, rather than producing a broken ISO.
HAS_BUSYBOX=0
for cand in "$ROOTFS/usr/bin/busybox" "$ROOTFS/bin/busybox" "$ROOTFS/usr/sbin/busybox"; do
    if [ -x "$cand" ]; then
        HAS_BUSYBOX=1
        break
    fi
done

if [ "$HAS_BUSYBOX" -eq 0 ]; then
    log "rootfs is missing BusyBox — refreshing packages with INCLUDE_DESKTOP=1"
    INCLUDE_DESKTOP=1 "$REPO_ROOT/rootfs/bootstrap.sh" "$ROOTFS"

    HAS_BUSYBOX=0
    for cand in "$ROOTFS/usr/bin/busybox" "$ROOTFS/bin/busybox" "$ROOTFS/usr/sbin/busybox"; do
        if [ -x "$cand" ]; then
            HAS_BUSYBOX=1
            break
        fi
    done
    [ "$HAS_BUSYBOX" -eq 1 ] ||
        die "rootfs bootstrap finished but BusyBox is still missing; check packages/base/runtime.list and bootstrap output"
fi

# Existing-partition installs need efibootmgr in the Live environment to add
# a UEFI entry without replacing another operating system's EFI fallback.
if [ ! -x "$ROOTFS/usr/bin/efibootmgr" ]; then
    log "rootfs is missing efibootmgr — refreshing package set with INCLUDE_DESKTOP=1"
    INCLUDE_DESKTOP=1 "$REPO_ROOT/rootfs/bootstrap.sh" "$ROOTFS"
    [ -x "$ROOTFS/usr/bin/efibootmgr" ] ||
        die "rootfs bootstrap finished but efibootmgr is still missing"
fi

# Cached desktop root filesystems may predate the graphical installer.
has_installer_gui() {
    [ -x "$ROOTFS/usr/bin/zenity" ] && [ -x "$ROOTFS/usr/bin/python3" ] &&
        [ -x "$ROOTFS/usr/bin/gnome-disks" ] && [ -x "$ROOTFS/usr/bin/ntfsresize" ]
}
if ! has_installer_gui; then
    log "rootfs is missing graphical installer dependencies"
    INCLUDE_DESKTOP=1 "$REPO_ROOT/rootfs/bootstrap.sh" "$ROOTFS"
    has_installer_gui || die "rootfs is missing zenity, python3, gnome-disks, or ntfsresize"
fi

# Package metadata and binaries under /usr can survive a partial bootstrap.
# Check the paths needed by switch_root, runit and the desktop session.
check_rootfs_boot_layout "$ROOTFS" || die "run ./build.sh to recreate the invalid rootfs"

# --- 2. Kernel ---
. "$REPO_ROOT/kernel/version.sh"
KIMG="$ROOTFS/boot/vmlinuz-$ATIKOS_KERNEL_RELEASE"
[ -s "$KIMG" ] || die "missing $KIMG; run ./build.sh to build and install this kernel"
grep -qx "CONFIG_FW_LOADER_COMPRESS_ZSTD=y" "$ROOTFS/boot/config-$ATIKOS_KERNEL_RELEASE" ||
    die "live kernel cannot load .zst firmware or config is missing; rebuild with ./build.sh"

# --- 3. Live overlay ---
log "injecting live-overlay/"

if [ -d "$REPO_ROOT/mklive/live-overlay" ]; then
    $SUDO cp -a "$REPO_ROOT/mklive/live-overlay/." "$ROOTFS/"
fi

# Cached BGOS builds used the same UID. NSS resolves the first entry,
# which makes polkit see "bgos" instead of the Live user "atikos".
if grep -q '^bgos:x:1000:1000:[^:]*:/home/bgos:' "$ROOTFS/etc/passwd" &&
   grep -q '^atikos:x:1000:1000:' "$ROOTFS/etc/passwd"; then
    log "removing obsolete BGOS Live account from image"
    $SUDO sed -i '/^bgos:/d' "$ROOTFS/etc/shadow"
    for db in group gshadow; do
        [ -f "$ROOTFS/etc/$db" ] || continue
        $SUDO sed -i '/^bgos:/d; s/:bgos,/:/g; s/,bgos,/,/g; s/,bgos$//; s/:bgos$/:/' "$ROOTFS/etc/$db"
    done
    $SUDO sed -i '/^bgos:/d' "$ROOTFS/etc/passwd"
fi
awk -F: '$3 == 1000 { n++; user=$1 } END { exit !(n == 1 && user == "atikos") }' \
    "$ROOTFS/etc/passwd" || die "expected atikos as the only UID 1000 account"

# The initramfs adds the scoped UDisks rule to the writable Live layer.
$SUDO rm -f "$ROOTFS/etc/polkit-1/rules.d/50-atikos-live.rules" \
    "$ROOTFS/etc/sudoers.d/10-bgos-live"

# Keep the live/install image's desktop config current even when reusing an
# existing cached rootfs (bootstrap/rebrand is not rerun by every ISO build).
log "syncing Sway and login defaults into rootfs"
$SUDO install -Dm644 "$REPO_ROOT/defaults/sway/config" \
    "$ROOTFS/home/atikos/.config/sway/config"
$SUDO install -Dm644 "$REPO_ROOT/defaults/sway/config" \
    "$ROOTFS/etc/skel/.config/sway/config"
$SUDO install -Dm644 "$REPO_ROOT/defaults/waybar/config.jsonc" \
    "$ROOTFS/home/atikos/.config/waybar/config.jsonc"
$SUDO install -Dm644 "$REPO_ROOT/defaults/waybar/config.jsonc" \
    "$ROOTFS/etc/skel/.config/waybar/config.jsonc"
$SUDO install -Dm644 "$REPO_ROOT/defaults/skel/.bash_profile" \
    "$ROOTFS/home/atikos/.bash_profile"
$SUDO install -Dm644 "$REPO_ROOT/defaults/skel/.bash_profile" \
    "$ROOTFS/etc/skel/.bash_profile"
$SUDO install -Dm755 "$REPO_ROOT/installer/atikos-install/atikos-install" \
    "$ROOTFS/usr/local/sbin/atikos-install"
$SUDO install -Dm755 "$REPO_ROOT/installer/atikos-install/atikos-install-gui" \
    "$ROOTFS/usr/local/bin/atikos-install-gui"
$SUDO chown 1000:1000 \
    "$ROOTFS/home/atikos/.config/sway/config" \
    "$ROOTFS/home/atikos/.bash_profile"

# --- 4. Squashfs ---
log "building squashfs → $SQUASHFS"

# The Live image uses the atikos account. Discard any inherited root verifier
# before packaging, including when rebuilding from an existing rootfs.
# Edit /etc/shadow directly instead of usermod -R: on the freshly built
# rootfs, shadow-utils' chroot mode can trip over missing login.defs or
# stale lock files and fail with opaque "cannot open /etc/passwd" errors.
if [ -f "$ROOTFS/etc/shadow" ] && grep -q '^root:' "$ROOTFS/etc/shadow"; then
    $SUDO sed -i 's/^root:[^:]*:/root:!:/' "$ROOTFS/etc/shadow"
fi

rm -f "$SQUASHFS"

$SUDO mksquashfs "$ROOTFS" "$SQUASHFS" \
    -comp zstd \
    -Xcompression-level 19 \
    -noappend \
    -no-progress \
    -e boot

log "  squashfs size: $(du -h "$SQUASHFS" | cut -f1)"

# --- 5. Stage ISO tree ---
log "staging ISO tree: $ISO_TREE"

$SUDO rm -rf "$ISO_TREE"
mkdir -p "$ISO_TREE/boot" "$ISO_TREE/live"

cp "$KIMG" "$ISO_TREE/boot/vmlinuz"
INCLUDE_CRYPTSETUP=1 "$REPO_ROOT/mklive/initramfs/build.sh" \
    "$ROOTFS" "$ISO_TREE/boot/install-initramfs" "$ATIKOS_KERNEL_RELEASE"
printf '%s\n' LUKS2 > "$ISO_TREE/live/luks2"

# Squashfs
log "installing rootfs.squashfs"

cp "$SQUASHFS" \
    "$ISO_TREE/live/rootfs.squashfs"

# --- 7. Limine ---
log "installing Limine"

"$REPO_ROOT/mklive/limine/install-limine.sh" \
    "$ROOTFS" \
    "$ISO_TREE"

# Required Limine boot files
[ -f "$ISO_TREE/boot/limine/limine-bios-cd.bin" ] ||
    die "missing Limine BIOS image"

[ -f "$ISO_TREE/boot/limine/limine-uefi-cd.bin" ] ||
    die "missing Limine UEFI image"

# Limine configuration
[ -f "$ISO_TREE/boot/limine/limine.conf" ] ||
    die "missing $ISO_TREE/boot/limine/limine.conf"

log "Limine configuration:"
sed 's/^/[build-iso]   /' "$ISO_TREE/boot/limine/limine.conf"

# Hash the exact staged media files. The manifest lives inside the booted
# initramfs, so another device cannot replace it along with the payload.
MANIFEST=$(mktemp)
trap 'rm -f -- "$MANIFEST"' EXIT
(
    cd "$ISO_TREE"
    sha256sum live/rootfs.squashfs live/luks2 boot/vmlinuz boot/install-initramfs \
        boot/limine/limine-bios.sys EFI/BOOT/BOOTX64.EFI
) > "$MANIFEST"
"$REPO_ROOT/mklive/initramfs/build.sh" \
    "$ROOTFS" "$INITRAMFS" "$ATIKOS_KERNEL_RELEASE" "$MANIFEST"
cp "$INITRAMFS" "$ISO_TREE/boot/initramfs"

# --- 8. xorriso: hybrid BIOS + UEFI ISO ---
log "generating ISO → $ISO_OUT"

rm -f "$ISO_OUT"

# ATIKOS_LEGACY_ONLY=1 — пропуска -isohybrid-gpt-basdat.
# Някои стари BIOS/CSM firmware виждат GPT и отказват Legacy boot от устройството.
# При Legacy-only таргет изхвърляме GPT, оставяме само MBR + Limine BIOS MBR код.
# UEFI boot от такъв ISO може да фейлне на строги firmware; за hybrid остави празно.
: "${ATIKOS_LEGACY_ONLY:=0}"

GPT_FLAG="-isohybrid-gpt-basdat"
if [ "$ATIKOS_LEGACY_ONLY" = "1" ]; then
    log "ATIKOS_LEGACY_ONLY=1 — build без GPT (Legacy BIOS first)"
    GPT_FLAG=""
fi

# shellcheck disable=SC2086
xorriso -as mkisofs \
    -iso-level 3 \
    -rock \
    -joliet \
    -volid ATIKOS_LIVE \
    -o "$ISO_OUT" \
    -b boot/limine/limine-bios-cd.bin \
        -no-emul-boot \
        -boot-load-size 4 \
        -boot-info-table \
    --efi-boot boot/limine/limine-uefi-cd.bin \
        -efi-boot-part --efi-boot-image \
        --protective-msdos-label \
        $GPT_FLAG \
    "$ISO_TREE"

[ -s "$ISO_OUT" ] ||
    die "ISO was not created"

log "ISO metadata:"
xorriso -indev "$ISO_OUT" -pvd_info 2>/dev/null |
    grep -E 'Volume id|System id' || true

# --- 9. Limine BIOS hybrid install (fatal) ---
# Без този стъпка MBR-ът остава protective-only и BIOS boot от USB ще
# фейлне тихо — firmware пада на следващия entry (често internal GRUB).
if command -v limine >/dev/null 2>&1; then
    LIMINE_BIN="limine"
elif [ -x "$ROOTFS/usr/bin/limine" ]; then
    LIMINE_BIN="$ROOTFS/usr/bin/limine"
    log "host limine missing; използвам $LIMINE_BIN от rootfs"
else
    die "limine binary not found (host или $ROOTFS/usr/bin/limine); BIOS USB boot ще е счупен"
fi

log "applying $LIMINE_BIN bios-install (hybrid USB boot)"
"$LIMINE_BIN" bios-install "$ISO_OUT" ||
    die "limine bios-install failed — ISO няма да бутне от USB в BIOS mode"

# --- 10. Verify boot structures ---
log "verifying boot sector + partition layout"
HEAD_HEX="$(dd if="$ISO_OUT" bs=512 count=1 status=none | od -An -tx1 -N8 | tr -d ' \n')"
case "$HEAD_HEX" in
    eb3c904c494d494e*)
        log "  OK: Limine BIOS boot sector present"
        ;;
    *)
        die "boot sector does not look like Limine (got: $HEAD_HEX)"
        ;;
esac

if command -v sfdisk >/dev/null 2>&1; then
    log "partition table:"
    sfdisk -d "$ISO_OUT" 2>/dev/null | sed 's/^/[build-iso]   /' || true
fi

log "DONE: $ISO_OUT ($(du -h "$ISO_OUT" | cut -f1))"
log ""
log "Next:"
log "  sudo dd if=$ISO_OUT of=/dev/sdX bs=4M status=progress conv=fsync"
log "  (замени /dev/sdX с твоята USB stick — ПРОВЕРИ 2 пъти)"
