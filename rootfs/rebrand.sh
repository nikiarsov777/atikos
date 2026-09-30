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
install -Dm755 "$REPO_ROOT/scripts/bgos-tty1-launch" \
    "$ROOTFS/usr/local/sbin/bgos-tty1-launch"

# Sway/Waybar/foot skeletons в /etc/skel (за нови users)
mkdir -p "$ROOTFS/etc/skel/.config/sway" \
         "$ROOTFS/etc/skel/.config/waybar" \
         "$ROOTFS/etc/skel/.config/foot"
cp "$REPO_ROOT/defaults/sway/config"           "$ROOTFS/etc/skel/.config/sway/config"
cp "$REPO_ROOT/defaults/waybar/config.jsonc"   "$ROOTFS/etc/skel/.config/waybar/config.jsonc"
cp "$REPO_ROOT/defaults/waybar/style.css"      "$ROOTFS/etc/skel/.config/waybar/style.css"
cp "$REPO_ROOT/defaults/foot/foot.ini"         "$ROOTFS/etc/skel/.config/foot/foot.ini"

# .bash_profile за auto-launch на Sway на tty1
if [ -f "$REPO_ROOT/defaults/skel/.bash_profile" ]; then
    cp "$REPO_ROOT/defaults/skel/.bash_profile" "$ROOTFS/etc/skel/.bash_profile"
fi

# --- RT limits ---
mkdir -p "$ROOTFS/etc/security/limits.d"
cat > "$ROOTFS/etc/security/limits.d/rt.conf" <<'EOF'
# BGOS: real-time user capabilities
@rtusers  -  rtprio     99
@rtusers  -  memlock    unlimited
@rtusers  -  nice       -20
EOF

# --- runit: enable core services ---
log "enabling runit services"
mkdir -p "$ROOTFS/etc/runit/runsvdir/default"
# agetty-ttyS0 = QEMU -nographic serial console
# seatd, dbus = required for non-root Wayland (M3+)
for sv in agetty-tty1 agetty-tty2 agetty-tty3 agetty-tty4 agetty-tty5 agetty-tty6 \
          agetty-ttyS0 udevd dhcpcd seatd dbus; do
    if [ -d "$ROOTFS/etc/sv/$sv" ]; then
        ln -sf "/etc/sv/$sv" "$ROOTFS/etc/runit/runsvdir/default/$sv"
    else
        log "  WARN: /etc/sv/$sv missing (package not installed?)"
    fi
done

# --- bgos user (M3: Wayland/Sway needs non-root) ---
# Creates group + user directly via /etc files (no chroot needed).
# UID/GID 1000 by convention. Installer M6 ще reprompt-ва username.
if [ ! -w "$ROOTFS/etc/passwd" ] || [ ! -w "$ROOTFS/etc/group" ]; then
    log "  ERROR: /etc/passwd or /etc/group not writable (need sudo)."
    log "         Rerun: sudo ./rootfs/rebrand.sh $ROOTFS"
    exit 1
fi
if true; then
    if ! grep -q '^bgos:' "$ROOTFS/etc/passwd" 2>/dev/null; then
        log "creating user 'bgos' (uid=1000)"
        # Group first
        echo 'bgos:x:1000:' >> "$ROOTFS/etc/group"
        # Supplementary groups (create if missing; add bgos to each)
        for g in video input audio wheel _seatd rtusers; do
            if grep -q "^${g}:" "$ROOTFS/etc/group" 2>/dev/null; then
                sed -i "s/^\(${g}:[^:]*:[^:]*:\)\(.*\)$/\1\2,bgos/; s/,,bgos/,bgos/; s/:,bgos/:bgos/" \
                    "$ROOTFS/etc/group"
            else
                # Auto-assign GIDs from 990 downward for BGOS-managed groups
                echo "${g}:x:$(awk -F: -v g="$g" 'BEGIN{n=990} $1==g{next} {if($3+0>=900&&$3+0<n)n=$3-1} END{print n}' "$ROOTFS/etc/group"):bgos" >> "$ROOTFS/etc/group"
            fi
        done
        # Passwd entry (empty password field → PAM decides; shadow separately)
        echo 'bgos:x:1000:1000:BGOS user:/home/bgos:/bin/bash' >> "$ROOTFS/etc/passwd"
        # Shadow: passwordless dev account (installer M6 ще set-не proper)
        if [ -w "$ROOTFS/etc/shadow" ]; then
            echo 'bgos::19000:0:99999:7:::' >> "$ROOTFS/etc/shadow"
        fi
        # Home dir from skel
        mkdir -p "$ROOTFS/home/bgos"
        if [ -d "$ROOTFS/etc/skel" ]; then
            cp -a "$ROOTFS/etc/skel/." "$ROOTFS/home/bgos/"
        fi
        # Chown 1000:1000 (numeric — chroot-free)
        chown -R 1000:1000 "$ROOTFS/home/bgos"
        log "  bgos user created (uid=1000, groups video/input/audio/wheel/_seatd/rtusers)"
    else
        log "  bgos user already present, skipping"
    fi
fi

# --- agetty-tty1: override run script (M3: Sway auto-launch) ---
# Void's default run script може да source-ва conf по нестандартен начин.
# За детерминизъм overwrite-ваме целия run script с наш deterministic
# вариант, който директно вика bgos-tty1-launch (setpriv → bash → sway).
if [ -d "$ROOTFS/etc/sv/agetty-tty1" ]; then
    if [ -w "$ROOTFS/etc/sv/agetty-tty1" ] || [ "$(id -u)" -eq 0 ]; then
        log "overriding /etc/sv/agetty-tty1/run (bgos autologin)"
        install -m 0755 "$REPO_ROOT/defaults/runit/agetty-tty1-run" \
            "$ROOTFS/etc/sv/agetty-tty1/run"
        # Remove any stale conf that could confuse debugging
        rm -f "$ROOTFS/etc/sv/agetty-tty1/conf" 2>/dev/null || true
    else
        log "  ERROR: /etc/sv/agetty-tty1 not writable (need sudo). Rerun:"
        log "         sudo ./rootfs/rebrand.sh $ROOTFS"
        exit 1
    fi
else
    log "  WARN: /etc/sv/agetty-tty1 missing (runit-void not installed?)"
fi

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
