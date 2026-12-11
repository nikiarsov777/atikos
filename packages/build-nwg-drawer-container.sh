#!/bin/sh
# SPDX-License-Identifier: MIT
# Runs inside the Void build container.

set -eu

echo "[nwg-drawer] installing build tools"
# Install utilities used by package hooks first: util-linux post-install hooks
# invoke find, and xbps-src itself uses a /bin/bash shebang.
xbps-install -Sy -R "$VOID_REPO" bash findutils
xbps-install -Sy -R "$VOID_REPO" git base-devel shadow util-linux

BUILD_UID="${BUILD_UID:?host build uid not set}"
BUILD_GID="${BUILD_GID:?host build gid not set}"
BUILD_CACHE=/build-cache
SRC="$BUILD_CACHE/void-packages"
BUILDER_HOME="$BUILD_CACHE/home"

if ! getent group "$BUILD_GID" >/dev/null 2>&1; then
	groupadd -o -g "$BUILD_GID" builder
fi
useradd -M -o -u "$BUILD_UID" -g "$BUILD_GID" \
	-d "$BUILDER_HOME" -s /bin/bash builder
mkdir -p "$BUILDER_HOME" "$SRC"
chown "$BUILD_UID:$BUILD_GID" "$BUILDER_HOME" "$SRC"

setpriv --reuid=builder --regid="$BUILD_GID" --init-groups -- \
	env HOME="$BUILDER_HOME" USER=builder LOGNAME=builder \
	GOPATH="$BUILDER_HOME/go" bash -c '
	set -eu
	SRC="/build-cache/void-packages"
	if [ ! -d "$SRC/.git" ]; then
		git clone --depth=1 https://github.com/void-linux/void-packages.git "$SRC"
	else
		if git -C "$SRC" ls-files --error-unmatch srcpkgs/nwg-drawer/template >/dev/null 2>&1; then
			git -C "$SRC" checkout -- srcpkgs/nwg-drawer
		else
			rm -rf "$SRC/srcpkgs/nwg-drawer"
		fi
		git -C "$SRC" pull --ff-only
	fi
	if git -C "$SRC" ls-files --error-unmatch srcpkgs/nwg-drawer/template >/dev/null 2>&1; then
		git -C "$SRC" checkout -- srcpkgs/nwg-drawer
	fi
	rm -rf "$SRC/srcpkgs/nwg-drawer"
	cp -R /atikos-template "$SRC/srcpkgs/nwg-drawer"
	cd "$SRC"
	bash ./xbps-src binary-bootstrap
	bash ./xbps-src pkg nwg-drawer
'

pkg="$(find "$SRC/hostdir/binpkgs" -type f -name 'nwg-drawer-*.xbps' -print | sort -V | tail -n 1)"
[ -n "$pkg" ] || {
	echo "[nwg-drawer] package build produced no XBPS archive" >&2
	exit 1
}

cp "$pkg" /atikos-repo/
xbps-rindex -a "/atikos-repo/${pkg##*/}"
printf '%s\n' "$BUILD_KEY" > /atikos-repo/.build-key

if git -C "$SRC" ls-files --error-unmatch srcpkgs/nwg-drawer/template >/dev/null 2>&1; then
	git -C "$SRC" checkout -- srcpkgs/nwg-drawer
else
	rm -rf "$SRC/srcpkgs/nwg-drawer"
fi

echo "[nwg-drawer] local XBPS repository ready"
