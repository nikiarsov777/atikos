#!/usr/bin/env bash
# SPDX-License-Identifier: MIT
# burn-iso.sh — flash atikOS live ISO to a USB stick.
#
# Wipes any residual MBR/GPT signatures (primary + backup) before dd, за да
# не остава стара ESP/GRUB от предишен install, която UEFI firmware може да
# покаже като boot entry.
set -euo pipefail

REPO_ROOT="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
ISO="$REPO_ROOT/build/atikos-live.iso"
TARGET="${1:-}"

if [[ -z "$TARGET" ]]; then
	echo "Usage: $0 /dev/sdX (whole USB disk, not a partition)" >&2
	exit 2
fi
if [[ ! -s "$ISO" ]]; then
	echo "ISO not found: $ISO" >&2
	exit 1
fi
if ! file -b "$ISO" | grep -qE 'DOS/MBR boot sector|ISO 9660'; then
	echo "ISO does not look like a bootable hybrid image: $ISO" >&2
	exit 1
fi
if [[ ! -b "$TARGET" ]] || [[ "$(lsblk -ndo TYPE "$TARGET")" != disk ]]; then
	echo "Target must be a whole disk device, not a partition: $TARGET" >&2
	exit 2
fi
# MOUNTPOINTS (plural, util-linux >= 2.37) with MOUNTPOINT fallback for older systems.
if lsblk -nrpo MOUNTPOINTS "$TARGET" 2>/dev/null | grep -q '[^[:space:]]' \
	|| lsblk -nrpo MOUNTPOINT "$TARGET" 2>/dev/null | grep -q '[^[:space:]]'; then
	echo "Unmount all partitions on $TARGET before writing." >&2
	exit 1
fi

# Prime sudo once so the password prompt doesn't surprise the user mid-run.
sudo -v

echo "Target device:"
lsblk -o NAME,SIZE,MODEL,TRAN,VENDOR "$TARGET" || true
echo

read -r -p "This erases all data on $TARGET. Type the device path to continue: " CONFIRM
if [[ "$CONFIRM" != "$TARGET" ]]; then
	echo "Confirmation did not match; cancelled." >&2
	exit 1
fi

echo "[burn-iso] wiping existing filesystem/partition signatures on $TARGET"
sudo wipefs -a "$TARGET" >/dev/null

if command -v sgdisk >/dev/null 2>&1; then
	echo "[burn-iso] zapping GPT primary + backup headers"
	sudo sgdisk --zap-all "$TARGET" >/dev/null || true
else
	# Fallback: zero first 4 MiB и последните 4 MiB (GPT backup live-ят в края).
	# Използваме byte-level seek през 512B sectors, за да хванем backup header
	# дори при устройства, чиито размер не е кратен точно на MiB.
	echo "[burn-iso] sgdisk not found; zeroing MBR + last 4 MiB manually"
	DEV_SIZE_BYTES="$(sudo blockdev --getsize64 "$TARGET")"
	LAST_SEEK_SECTORS=$(( (DEV_SIZE_BYTES - 4 * 1024 * 1024) / 512 ))
	sudo dd if=/dev/zero of="$TARGET" bs=1M count=4 conv=fsync status=none
	sudo dd if=/dev/zero of="$TARGET" bs=512 count=8192 seek="$LAST_SEEK_SECTORS" conv=fsync status=none || true
fi

sync
sudo partprobe "$TARGET" 2>/dev/null || true

echo "[burn-iso] writing ISO (this can take several minutes)…"
sudo dd if="$ISO" of="$TARGET" bs=4M status=progress conv=fsync oflag=direct && sync

sudo partprobe "$TARGET" 2>/dev/null || true

echo "[burn-iso] verifying boot sector on $TARGET"
HEAD_HEX="$(sudo dd if="$TARGET" bs=512 count=1 status=none | od -An -tx1 -N8 | tr -d ' \n')"
case "$HEAD_HEX" in
	eb3c904c494d494e45*)
		echo "[burn-iso] OK: Limine BIOS boot sector detected (eb 3c 90 'LIMINE')."
		;;
	*)
		echo "[burn-iso] WARNING: boot sector does not look like Limine (got: $HEAD_HEX)" >&2
		echo "[burn-iso] BIOS boot may fail; UEFI boot може все пак да проработи." >&2
		;;
esac

echo "[burn-iso] DONE. Safe to remove $TARGET."
