#!/bin/sh
# SPDX-License-Identifier: MIT
# rootfs/rebrand.sh — replace Void identity with BGOS, install BGOS defaults.
#
# Usage: ./rebrand.sh <ROOTFS_DIR>

set -eu

ROOTFS="${1:?rootfs dir required}"
REPO_ROOT="$(cd "$(dirname "$0")/.." && pwd)"

[ -d "$ROOTFS" ] || { echo "not a directory: $ROOTFS" >&2; exit 1; }

log() { printf '[rebrand] %s\n' "$*"; }

# --- /etc/os-release ---
log "writing /etc/os-release"
cat > "$ROOTFS/etc/os-release" <<'EOF'
NAME="BGOS"
PRETTY_NAME="BGOS (BullGharOS)"
ID=bgos
ID_LIKE=void
VERSION="0.0-alpha"
VERSION_ID="0.0"
HOME_URL="https://github.com/anomalyco/opencode"
EOF

# --- Hostname (default; installer ще замени) ---
echo "bgos" > "$ROOTFS/etc/hostname"

# --- /etc/issue (login banner) ---
log "writing /etc/issue"
cat > "$ROOTFS/etc/issue" <<'EOF'
BGOS \r (\n) (\l)

EOF

# --- MOTD ---
cat > "$ROOTFS/etc/motd" <<'EOF'

Welcome to BGOS (BullGharOS) — real-time minimal Linux.

EOF

# --- Remove Void artwork if present ---
rm -f "$ROOTFS/usr/share/backgrounds/void"*.png 2>/dev/null || true

# --- Install BGOS defaults ---
log "installing BGOS defaults"
install -Dm755 "$REPO_ROOT/scripts/bgos-rt-tune" \
    "$ROOTFS/usr/local/sbin/bgos-rt-tune"

# Sway/Waybar/foot skeletons в /etc/skel (за нови users)
mkdir -p "$ROOTFS/etc/skel/.config/sway" \
         "$ROOTFS/etc/skel/.config/waybar" \
         "$ROOTFS/etc/skel/.config/foot"
cp "$REPO_ROOT/defaults/sway/config"           "$ROOTFS/etc/skel/.config/sway/config"
cp "$REPO_ROOT/defaults/waybar/config.jsonc"   "$ROOTFS/etc/skel/.config/waybar/config.jsonc"
cp "$REPO_ROOT/defaults/waybar/style.css"      "$ROOTFS/etc/skel/.config/waybar/style.css"
cp "$REPO_ROOT/defaults/foot/foot.ini"         "$ROOTFS/etc/skel/.config/foot/foot.ini"

# --- RT limits ---
mkdir -p "$ROOTFS/etc/security/limits.d"
cat > "$ROOTFS/etc/security/limits.d/rt.conf" <<'EOF'
# BGOS: real-time user capabilities
@rtusers  -  rtprio     99
@rtusers  -  memlock    unlimited
@rtusers  -  nice       -20
EOF

# --- runit: enable core services (M2 minimum) ---
log "enabling runit services"
mkdir -p "$ROOTFS/etc/runit/runsvdir/default"
# agetty-ttyS0 = QEMU -nographic serial console
for sv in agetty-tty1 agetty-tty2 agetty-tty3 agetty-tty4 agetty-tty5 agetty-tty6 \
          agetty-ttyS0 udevd dhcpcd; do
    if [ -d "$ROOTFS/etc/sv/$sv" ]; then
        ln -sf "/etc/sv/$sv" "$ROOTFS/etc/runit/runsvdir/default/$sv"
    else
        log "  WARN: /etc/sv/$sv missing (package not installed?)"
    fi
done

# --- agetty-ttyS0 autologin (dev/QEMU serial console) ---
# PAM в minimal Void bootstrap няма system-local-login → normal login fail-ва.
# Autologin заобикаля PAM за serial console. За реални TTY-и (tty1..6)
# в installed system, installer ще инсталира правилния PAM base.
if [ -d "$ROOTFS/etc/sv/agetty-ttyS0" ] && [ -w "$ROOTFS/etc/sv/agetty-ttyS0" ]; then
    log "enabling autologin on ttyS0 (dev)"
    cat > "$ROOTFS/etc/sv/agetty-ttyS0/conf" <<'AGETTY_EOF'
# Skip login/PAM entirely: exec /bin/bash directly as PID 1's child.
# -n = no login prompt; -l /bin/bash = exec this instead of /bin/login.
GETTY_ARGS="-L -n -l /bin/bash --noclear"
if [ -x /sbin/agetty -o -x /bin/agetty ]; then
    GETTY_ARGS="${GETTY_ARGS} -8"
fi
BAUD_RATE=115200
TERM_NAME=vt100
AGETTY_EOF
fi

# --- Passwordless root (dev only; installer M6 ще set-не proper) ---
# Директно editing на /etc/shadow (по-надежден от chroot passwd -d).
if [ -w "$ROOTFS/etc/shadow" ]; then
    log "setting root to passwordless (dev)"
    sed -i 's|^root:[^:]*:|root::|' "$ROOTFS/etc/shadow"
elif [ -f "$ROOTFS/etc/shadow" ]; then
    log "  WARN: /etc/shadow not writable (root-owned?); skipping passwd -d"
    log "        run: sudo sed -i 's|^root:[^:]*:|root::|' $ROOTFS/etc/shadow"
fi

log "rebrand complete"
