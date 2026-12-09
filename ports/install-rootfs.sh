#!/bin/sh
set -eu
HERE=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
root=${1:?rootfs required}
install -Dm755 "$HERE/port" "$root/usr/bin/port"
install -Dm755 "$HERE/watch-run" "$root/etc/sv/portd/run"
install -d -m755 "$root/port"
ln -sfnT /etc/sv/portd "$root/etc/runit/runsvdir/default/portd"
if ! grep -qx '/usr/bin/port _boot' "$root/etc/rc.local"; then
    printf '\n/usr/bin/port _boot\n' >> "$root/etc/rc.local"
fi
chmod +x "$root/etc/rc.local"
if [ -f "$HERE/../build/ports/.catalog.json" ]; then
    cp -a --no-preserve=ownership "$HERE/../build/ports/." "$root/port/"
fi
