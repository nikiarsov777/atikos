#!/bin/sh
# SPDX-License-Identifier: MIT
set -eu
HERE=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
root=${1:?rootfs required}

# Core CLI.
install -Dm755 "$HERE/port" "$root/usr/bin/port"

# runit supervisor that reaps expired activations every 5s.
install -Dm755 "$HERE/watch-run" "$root/etc/sv/portd/run"
ln -sfnT /etc/sv/portd "$root/etc/runit/runsvdir/default/portd"

# Pure-software store.
install -d -m755 "$root/port"
# Mutable runtime state (catalog + ignited manifest).
install -d -m755 "$root/var/lib/port"

# Shell completions.
install -Dm644 "$HERE/completions/port.bash" \
    "$root/usr/share/bash-completion/completions/port"
install -Dm644 "$HERE/completions/_port" \
    "$root/usr/share/zsh/site-functions/_port"

# Boot-time sweep covers crashes where the supervisor could not expire ignites
# before shutdown.
if ! grep -qx '/usr/bin/port _boot' "$root/etc/rc.local"; then
    printf '\n/usr/bin/port _boot\n' >> "$root/etc/rc.local"
fi
chmod +x "$root/etc/rc.local"

# Seed the built package set and canonical catalog path.
if [ -f "$HERE/../build/ports/catalog.json" ]; then
    # Copy every built package directory into /port but skip the catalog file
    # itself — it lives under /var/lib/port on the target.
    for entry in "$HERE/../build/ports/"*; do
        [ -e "$entry" ] || continue
        base=$(basename -- "$entry")
        case "$base" in
            catalog.json|.catalog.json|.*) continue ;;
        esac
        cp -a --no-preserve=ownership "$entry" "$root/port/"
    done
    install -Dm644 "$HERE/../build/ports/catalog.json" \
        "$root/var/lib/port/catalog.json"
fi
