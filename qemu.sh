#!/usr/bin/env bash
set -euo pipefail

REPO_ROOT="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
ISO="$REPO_ROOT/build/bgos-live.iso"

if [[ ! -s "$ISO" ]]; then
	echo "[qemu] ISO not found: $ISO" >&2
	echo "[qemu] build it first with: ./build.sh" >&2
	exit 1
fi

exec qemu-system-x86_64 \
  -enable-kvm \
  -m 4G \
  -device virtio-vga-gl \
  -display gtk,gl=on,zoom-to-fit=on \
  -cdrom "$ISO" \
  -boot order=d \
  -snapshot
