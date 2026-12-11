#!/usr/bin/env bash
set -euo pipefail

REPO_ROOT="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
ISO="$REPO_ROOT/build/atikos-live.iso"
DEFAULT_TARGET="$REPO_ROOT/build/qemu-install-target.qcow2"
TARGET="${ATIKOS_INSTALL_TARGET:-$DEFAULT_TARGET}"
BOOT_TARGET="${ATIKOS_BOOT_TARGET:-0}"
OVMF="${ATIKOS_QEMU_OVMF:-}"
QEMU_XRES="${ATIKOS_QEMU_XRES:-1600}"
QEMU_YRES="${ATIKOS_QEMU_YRES:-900}"

if [[ ! -s "$ISO" ]]; then
	echo "[qemu] ISO not found: $ISO" >&2
	echo "[qemu] build it first with: ./build.sh" >&2
	exit 1
fi

if [[ -z "${ATIKOS_INSTALL_TARGET:-}" && ! -s "$TARGET" ]]; then
	command -v qemu-img >/dev/null 2>&1 || {
		echo "[qemu] qemu-img is required to create the persistent installer target" >&2
		exit 1
	}
	qemu-img create -f qcow2 "$TARGET" 16G
fi

if [[ -n "${ATIKOS_INSTALL_TARGET:-}" && ! -e "$TARGET" ]]; then
	echo "[qemu] install target does not exist: $TARGET" >&2
	exit 1
fi

if [[ -b "$TARGET" ]]; then
	if [[ ! -r "$TARGET" || ! -w "$TARGET" ]]; then
		echo "[qemu] no read/write access to block target: $TARGET" >&2
		echo "[qemu] unmount it on the host and grant this user access before starting QEMU" >&2
		exit 1
	fi
	if lsblk -nrpo MOUNTPOINTS "$TARGET" 2>/dev/null | grep -q '[^[:space:]]'; then
		echo "[qemu] target has mounted filesystems; unmount it before attaching: $TARGET" >&2
		exit 1
	fi
	TARGET_FORMAT=raw
elif [[ "$TARGET" == *.qcow2 ]]; then
	TARGET_FORMAT=qcow2
else
	TARGET_FORMAT=raw
fi

if [[ -b "$TARGET" ]]; then
	echo "[qemu] installer target: physical block device $TARGET"
else
	echo "[qemu] installer target: virtual disk file $TARGET (guest /dev/sda writes only to this file)"
fi

BOOT_ORDER=d
if [[ "$BOOT_TARGET" == 1 ]]; then
	BOOT_ORDER=c
fi

OVMF_ARGS=()
if [[ -n "$OVMF" ]]; then
	[[ -r "$OVMF" ]] || { echo "[qemu] OVMF firmware not readable: $OVMF" >&2; exit 1; }
	OVMF_ARGS=(-bios "$OVMF")
fi

exec qemu-system-x86_64 \
  -enable-kvm \
  -cpu host \
  -smp 4 \
  -m 4G \
  -vga none \
  -device "virtio-vga-gl,xres=$QEMU_XRES,yres=$QEMU_YRES" \
  -device qemu-xhci,id=usb \
  -display "gtk,gl=on,zoom-to-fit=on,window-close=on,show-menubar=on,full-screen=${ATIKOS_QEMU_FULLSCREEN:-off}" \
  -cdrom "$ISO" \
  -drive "if=none,id=installtarget,file=$TARGET,format=$TARGET_FORMAT,cache=writeback" \
  -device usb-storage,bus=usb.0,drive=installtarget,removable=on \
  -boot "order=$BOOT_ORDER" \
  "${OVMF_ARGS[@]}"
