#!/bin/sh
# SPDX-License-Identifier: MIT
# qemu-bench.sh — cyclictest RT latency benchmark в QEMU + baseline compare.
#
# Usage:
#   ./qemu-bench.sh                     # run + compare vs baseline.json
#   ./qemu-bench.sh --record            # run + write baseline.json
#
# Изисква host: cyclictest (Debian: apt install rt-tests), qemu-system-x86_64.
#
# Забележка: QEMU НЕ Е представителна среда за реален RT latency.
# Тестът е regression detector (config/build pipeline), не hardware benchmark.

set -eu

REPO_ROOT="$(cd "$(dirname "$0")/.." && pwd)"
. "$REPO_ROOT/kernel/version.sh"
KVER="${KVER:-$ATIKOS_KERNEL_VERSION}"
RTVER="${RTVER:-$ATIKOS_RT_VERSION}"
WORKDIR="${WORKDIR:-$REPO_ROOT/build}"
KIMG="$WORKDIR/linux-${KVER}/arch/x86/boot/bzImage"
BASELINE="$REPO_ROOT/kernel/qemu/baseline.json"
REPORT="$REPO_ROOT/kernel/qemu/cyclictest-reference.txt"
TOLERANCE_PCT="${TOLERANCE_PCT:-20}"

MODE="compare"
[ "${1:-}" = "--record" ] && MODE="record"

[ -f "$KIMG" ] || { echo "kernel not built: $KIMG" >&2; exit 1; }
CT="$(command -v cyclictest || true)"
[ -x "$CT" ] || { echo "cyclictest not found. Install: sudo apt install rt-tests" >&2; exit 1; }

# --- Build initramfs с glibc + cyclictest ---
IRD="$WORKDIR/initramfs-bench"
rm -rf "$IRD"
for d in bin sbin etc proc sys dev tmp run lib lib64 usr/bin; do
    mkdir -p "$IRD/$d"
done

BB="$(command -v busybox)"
cp "$BB" "$IRD/bin/busybox"
for a in sh ls cat mount umount echo mkdir ln poweroff uname dmesg sleep tail head grep awk sort tr; do
    ln -sf busybox "$IRD/bin/$a"
done
cp "$CT" "$IRD/usr/bin/cyclictest"

# Copy required libs for busybox + cyclictest
copy_libs() {
    bin="$1"
    LDSO="$(ldd "$bin" 2>/dev/null | awk '/ld-linux/ {print $1}')"
    [ -n "$LDSO" ] && [ -e "$LDSO" ] && cp -Ln "$LDSO" "$IRD/lib64/" 2>/dev/null || true
    ldd "$bin" 2>/dev/null | awk '/=>/ {print $3}' | while read -r lib; do
        [ -e "$lib" ] || continue
        cp -Ln "$lib" "$IRD/lib/" 2>/dev/null || true
    done
}
copy_libs "$BB"
copy_libs "$CT"

# init script: run cyclictest, print magic markers for parsing
cat > "$IRD/init" <<'EOF'
#!/bin/sh
mount -t proc     proc     /proc
mount -t sysfs    sysfs    /sys
mount -t devtmpfs devtmpfs /dev
echo "== atikOS QEMU bench =="
uname -a
[ -r /sys/kernel/realtime ] && echo "realtime: $(cat /sys/kernel/realtime)"
echo "-- cyclictest start --"
# short but statistically usable run для CI
/usr/bin/cyclictest -q -l 20000 -p 80 -i 200 -m -D 10 -h 400 2>&1 | tail -20
echo "-- cyclictest end --"
poweroff -f
EOF
chmod +x "$IRD/init"

INITRD="$WORKDIR/initramfs-bench.cpio.gz"
( cd "$IRD" && find . | cpio -o -H newc 2>/dev/null | gzip -1 > "$INITRD" )

# --- Boot + capture ---
LOG="$WORKDIR/qemu-bench.log"
timeout 60 qemu-system-x86_64 \
    -m 1G -smp 2 -cpu host -enable-kvm \
    -kernel "$KIMG" -initrd "$INITRD" \
    -append "console=ttyS0 quiet preempt=full" \
    -nographic -no-reboot 2>/dev/null | tee "$LOG" >/dev/null || true

# --- Parse ---
# cyclictest histogram summary: "# Max Latencies: NNNNN"
MAX=$(grep -oE '# Max Latencies:[[:space:]]*[0-9]+' "$LOG" | awk '{print $NF}' | sed 's/^0*//;s/^$/0/' | sort -n | tail -1)
AVG=$(grep -oE '# Avg Latencies:[[:space:]]*[0-9]+' "$LOG" | awk '{print $NF}' | sed 's/^0*//;s/^$/0/' | sort -n | tail -1)
MIN=$(grep -oE '# Min Latencies:[[:space:]]*[0-9]+' "$LOG" | awk '{print $NF}' | sed 's/^0*//;s/^$/0/' | sort -n | head -1)

[ -n "$MAX" ] || { echo "failed to parse cyclictest output" >&2; cat "$LOG" >&2; exit 1; }

# --- Report ---
mkdir -p "$(dirname "$BASELINE")"
{
    echo "date:    $(date -Iseconds)"
    echo "kernel:  $KVER"
    echo "host:    $(uname -n) ($(uname -r))"
    echo "min_us:  $MIN"
    echo "avg_us:  $AVG"
    echo "max_us:  $MAX"
} > "$REPORT"
cat "$REPORT"

# --- Record or compare ---
if [ "$MODE" = "record" ]; then
    HOST_KERN="$(uname -r)"
    HOST_NAME="$(uname -n)"
    cat > "$BASELINE" <<EOF
{
  "type": "qemu-development-baseline",
  "reference_hardware": false,
  "purpose": "M1 CI regression baseline",
  "host": "$HOST_NAME",
  "host_kernel": "$HOST_KERN",
  "guest_arch": "x86_64",
  "profile": "qemu",
  "kernel": "$KVER-$RTVER",
  "recorded_at": "$(date -Iseconds)",
  "cyclictest": {
    "args": "-q -l 20000 -p 80 -i 200 -m -D 10 -h 400",
    "min_us": $MIN,
    "avg_us": $AVG,
    "max_us": $MAX
  },
  "tolerance_pct": $TOLERANCE_PCT
}
EOF
    echo
    echo "baseline recorded: $BASELINE"
    exit 0
fi

# Compare — primary signal is AVG (stable). MAX is noisy in QEMU (informational).
# Regression detection: ако kernel загуби PREEMPT_RT, avg скача 10-100x.
[ -f "$BASELINE" ] || { echo "no baseline yet; run: $0 --record" >&2; exit 2; }
BAVG=$(grep -oE '"avg_us":[[:space:]]*[0-9]+' "$BASELINE" | awk -F: '{print $2}' | tr -d ' ')
BMAX=$(grep -oE '"max_us":[[:space:]]*[0-9]+' "$BASELINE" | awk -F: '{print $2}' | tr -d ' ')

# avg тест: строг (+TOLERANCE_PCT). Използваме max(1, baseline_avg) за деление.
AVG_BASE=$(( BAVG > 0 ? BAVG : 1 ))
AVG_LIMIT=$(( AVG_BASE * (100 + TOLERANCE_PCT) / 100 ))
[ "$AVG_LIMIT" -lt 3 ] && AVG_LIMIT=3   # floor: sub-µs jitter в измерването

# max тест: informational, wide (2x) — за регистриране на голяма деградация
MAX_LIMIT=$(( BMAX * 3 ))

echo
echo "reference:   avg=${BAVG}µs  max=${BMAX}µs"
echo "measured:    avg=${AVG}µs  max=${MAX}µs"
echo "limits:      avg<=${AVG_LIMIT}µs (strict +${TOLERANCE_PCT}%, floor 3)  max<=${MAX_LIMIT}µs (informational 3x)"

fail=0
if [ "$AVG" -gt "$AVG_LIMIT" ]; then
    echo "FAIL: avg latency ${AVG}µs exceeds ${AVG_LIMIT}µs" >&2
    fail=1
fi
if [ "$MAX" -gt "$MAX_LIMIT" ]; then
    echo "FAIL: max latency ${MAX}µs exceeds ${MAX_LIMIT}µs (major regression)" >&2
    fail=1
fi

if [ "$fail" -eq 0 ]; then
    printf 'PASS: avg=%sµs (base %sµs), max=%sµs (base %sµs, noisy)\n' \
        "$AVG" "$BAVG" "$MAX" "$BMAX"
    exit 0
fi
exit 1
