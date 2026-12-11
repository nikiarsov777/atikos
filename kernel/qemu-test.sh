#!/bin/sh
# SPDX-License-Identifier: MIT
# qemu-test.sh — boot atikOS RT kernel в QEMU с busybox initramfs
#
# Usage: ./qemu-test.sh [KVER]
#
# Изисква: qemu-system-x86_64, busybox-static (или busybox от host)

set -eu

REPO_ROOT="$(cd "$(dirname "$0")/.." && pwd)"
. "$REPO_ROOT/kernel/version.sh"
KVER="${1:-$ATIKOS_KERNEL_VERSION}"
WORKDIR="${WORKDIR:-$REPO_ROOT/build}"
KIMG="$WORKDIR/linux-${KVER}/arch/x86/boot/bzImage"
INITRD="$WORKDIR/initramfs.cpio.gz"

[ -f "$KIMG" ] || { echo "kernel не е билднат: $KIMG" >&2; exit 1; }

# --- Build minimal initramfs (busybox + init скрипт) ---
build_initramfs() {
    IRD="$WORKDIR/initramfs"
    rm -rf "$IRD"
    for d in bin sbin etc proc sys dev tmp run; do
        mkdir -p "$IRD/$d"
    done

    # busybox: prefer static; fall back to dynamic + copy libs
    BB=""
    for cand in /usr/bin/busybox.static /bin/busybox.static /usr/sbin/busybox.static; do
        [ -x "$cand" ] && BB="$cand" && break
    done
    if [ -z "$BB" ]; then
        BB="$(command -v busybox || true)"
    fi
    [ -x "$BB" ] || { echo "busybox not found on host" >&2; exit 1; }
    cp "$BB" "$IRD/bin/busybox"

    # If dynamic, copy interpreter + required shared libs
    if ldd "$BB" >/dev/null 2>&1; then
        mkdir -p "$IRD/lib" "$IRD/lib64"
        LDSO="$(ldd "$BB" | awk '/ld-linux/ {print $1}')"
        if [ -n "$LDSO" ] && [ -e "$LDSO" ]; then
            cp -L "$LDSO" "$IRD/lib64/"
        fi
        ldd "$BB" | awk '/=>/ {print $3}' | while read -r lib; do
            [ -e "$lib" ] || continue
            cp -L "$lib" "$IRD/lib/"
        done
        echo "note: dynamic busybox; copied interpreter + libs into initramfs"
    fi

    for a in sh ls cat mount umount echo mkdir ln poweroff reboot uname dmesg free grep; do
        ln -sf busybox "$IRD/bin/$a"
    done

    # init
    cat > "$IRD/init" <<'EOF'
#!/bin/sh
mount -t proc     proc     /proc
mount -t sysfs    sysfs    /sys
mount -t devtmpfs devtmpfs /dev

cat <<BANNER

  ____   ____  ___  ____
 | __ ) / ___|/ _ \/ ___|
 |  _ \| |  _| | | \___ \
 | |_) | |_| | |_| |___) |
 |____/ \____|\___/|____/   RT test boot

BANNER

uname -a
echo
grep -E 'PREEMPT|MODEL' /proc/version || true
echo
echo "Type 'poweroff' to exit QEMU."
exec /bin/sh
EOF
    chmod +x "$IRD/init"

    ( cd "$IRD" && find . | cpio -o -H newc 2>/dev/null | gzip -9 > "$INITRD" )
    echo "initramfs: $INITRD ($(du -h "$INITRD" | cut -f1))"
}

build_initramfs

# --- Boot ---
exec qemu-system-x86_64 \
    -m 512M \
    -smp 2 \
    -kernel "$KIMG" \
    -initrd "$INITRD" \
    -append "console=ttyS0 quiet preempt=full" \
    -nographic \
    -no-reboot
