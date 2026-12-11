#!/bin/sh
# SPDX-License-Identifier: MIT
# Build nwg-drawer once, keeping the XBPS/Go caches across rootfs rebuilds.

set -eu

REPO_ROOT="$(cd "$(dirname "$0")/.." && pwd)"
OUT="${1:?usage: build-nwg-drawer-repo.sh OUTPUT_DIR}"
VOID_IMAGE="${VOID_IMAGE:-ghcr.io/void-linux/void-glibc:latest}"
VOID_REPO="${VOID_REPO:-https://repo-default.voidlinux.org/current}"
CACHE="$REPO_ROOT/build/nwg-drawer-cache"

if [ -n "${SUDO_UID:-}" ] && [ "$SUDO_UID" -ne 0 ]; then
	BUILD_UID="$SUDO_UID"
	BUILD_GID="${SUDO_GID:-$SUDO_UID}"
elif [ "$(id -u)" -ne 0 ]; then
	BUILD_UID="$(id -u)"
	BUILD_GID="$(id -g)"
else
	BUILD_UID="$(stat -c '%u' "$REPO_ROOT")"
	BUILD_GID="$(stat -c '%g' "$REPO_ROOT")"
	[ "$BUILD_UID" -ne 0 ] || BUILD_UID=1000
	[ "$BUILD_GID" -ne 0 ] || BUILD_GID=1000
fi

mkdir -p "$OUT" "$CACHE"
if [ "$(id -u)" -eq 0 ]; then
	chown "$BUILD_UID:$BUILD_GID" "$CACHE"
fi

BUILD_KEY="$(sha256sum \
	"$REPO_ROOT/packages/srcpkgs/nwg-drawer/template" \
	"$REPO_ROOT/packages/build-nwg-drawer-container.sh" |
	sha256sum | cut -d ' ' -f 1)"

if [ -r "$OUT/.build-key" ] && [ "$(cat "$OUT/.build-key")" = "$BUILD_KEY" ]; then
	for pkg in "$OUT"/nwg-drawer-*.xbps; do
		if [ -s "$pkg" ]; then
			echo "[nwg-drawer] cached package is current; skipping clone and rebuild"
			exit 0
		fi
	done
fi

echo "[nwg-drawer] cache miss; building with persistent source and Go caches"

docker run --rm --privileged \
	-v "$REPO_ROOT/packages/srcpkgs/nwg-drawer:/atikos-template:ro" \
	-v "$REPO_ROOT/packages/build-nwg-drawer-container.sh:/atikos-build.sh:ro" \
	-v "$OUT:/atikos-repo" \
	-v "$CACHE:/build-cache" \
	-e XBPS_ARCH=x86_64 \
	-e VOID_REPO="$VOID_REPO" \
	-e BUILD_UID="$BUILD_UID" \
	-e BUILD_GID="$BUILD_GID" \
	-e BUILD_KEY="$BUILD_KEY" \
	"$VOID_IMAGE" \
	sh /atikos-build.sh
