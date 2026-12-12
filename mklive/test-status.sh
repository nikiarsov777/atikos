#!/bin/sh
set -eu
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
# Exercise the initramfs functions without mounting devices or running PID 1.
sed -n '/^verify_live_source() {/,/^}/p; /^verify_with_status() {/,/^}/p' \
    "$(dirname "$0")/initramfs/init" |
    sed "s|/live-source|$tmp|g; s|/etc/atikos-live.sha256|$tmp/manifest|g; s|>/dev/console|>>$tmp/output|g" > "$tmp/functions"
. "$tmp/functions"
mkdir "$tmp/live"
if verify_with_status; then exit 1; fi
test ! -e "$tmp/output"
echo original > "$tmp/live/rootfs.squashfs"
(cd "$tmp" && sha256sum live/rootfs.squashfs > manifest)
sha256sum() {
    sleep 1.5
    command sha256sum "$@"
}
verify_with_status
grep -q 'Checking media integrity... 1s' "$tmp/output"
grep -q 'OK' "$tmp/output"
echo changed > "$tmp/live/rootfs.squashfs"
if verify_with_status; then exit 1; fi
grep -q 'FAILED' "$tmp/output"
if kill -0 "$ticker" 2>/dev/null; then exit 1; fi
