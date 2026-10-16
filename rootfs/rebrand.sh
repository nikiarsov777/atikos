#!/bin/sh
# SPDX-License-Identifier: MIT
# rootfs/rebrand.sh — replace Void identity with BGOS, install BGOS defaults.
#
# Usage:
#   ./rebrand.sh <ROOTFS_DIR>
#
# Env:
#   DEV_MODE=1
#       Enable development-only conveniences:
#         - passwordless root
#         - serial console autologin
#
# Default:
#   DEV_MODE=0
#       No passwordless root and no serial autologin.
#
# Note:
#   Sway/tty1 autologin is currently BGOS desktop behavior and remains
#   enabled when agetty-tty1 exists.

set -eu

ROOTFS="${1:?rootfs dir required}"
REPO_ROOT="$(cd "$(dirname "$0")/.." && pwd)"

DEV_MODE="${DEV_MODE:-0}"

[ -d "$ROOTFS" ] ||
    {
        echo "not a directory: $ROOTFS" >&2
        exit 1
    }

# usermod/groupmod require an absolute path for their -R chroot option.
ROOTFS="$(cd "$ROOTFS" && pwd -P)"

log() {
    printf '[rebrand] %s\n' "$*"
}

die() {
    printf '[rebrand] ERROR: %s\n' "$*" >&2
    exit 1
}

# ---------------------------------------------------------------------------
# Preflight
# ---------------------------------------------------------------------------

[ -d "$ROOTFS/etc" ] ||
    die "rootfs missing /etc"

[ -f "$ROOTFS/etc/passwd" ] ||
    die "rootfs missing /etc/passwd"

[ -f "$ROOTFS/etc/group" ] ||
    die "rootfs missing /etc/group"

# ---------------------------------------------------------------------------
# /etc/os-release
# ---------------------------------------------------------------------------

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

# ---------------------------------------------------------------------------
# Hostname
# ---------------------------------------------------------------------------

log "setting default hostname"

echo "bgos" > "$ROOTFS/etc/hostname"

# ---------------------------------------------------------------------------
# /etc/issue
# ---------------------------------------------------------------------------

log "writing /etc/issue"

cat > "$ROOTFS/etc/issue" <<'EOF'
BGOS \r (\n) (\l)

EOF

# ---------------------------------------------------------------------------
# MOTD
# ---------------------------------------------------------------------------

cat > "$ROOTFS/etc/motd" <<'EOF'

Welcome to BGOS (BullGharOS) — real-time minimal Linux.

EOF

# ---------------------------------------------------------------------------
# Remove Void artwork
# ---------------------------------------------------------------------------

rm -f \
    "$ROOTFS/usr/share/backgrounds/void"*.png \
    2>/dev/null || true

# ---------------------------------------------------------------------------
# BGOS runtime helpers
# ---------------------------------------------------------------------------

log "installing BGOS defaults"

[ -f "$REPO_ROOT/scripts/bgos-rt-tune" ] ||
    die "missing scripts/bgos-rt-tune"

[ -f "$REPO_ROOT/scripts/bgos-tty1-launch" ] ||
    die "missing scripts/bgos-tty1-launch"

install -Dm755 \
    "$REPO_ROOT/scripts/bgos-rt-tune" \
    "$ROOTFS/usr/local/sbin/bgos-rt-tune"

install -Dm755 \
    "$REPO_ROOT/scripts/bgos-tty1-launch" \
    "$ROOTFS/usr/local/sbin/bgos-tty1-launch"

# ---------------------------------------------------------------------------
# Desktop defaults
# ---------------------------------------------------------------------------

log "installing desktop skeleton"

mkdir -p \
    "$ROOTFS/etc/skel/.config/sway" \
    "$ROOTFS/etc/skel/.config/waybar" \
    "$ROOTFS/etc/skel/.config/foot"

install -Dm644 \
    "$REPO_ROOT/defaults/sway/config" \
    "$ROOTFS/etc/skel/.config/sway/config"

install -Dm644 \
    "$REPO_ROOT/defaults/waybar/config.jsonc" \
    "$ROOTFS/etc/skel/.config/waybar/config.jsonc"

install -Dm644 \
    "$REPO_ROOT/defaults/waybar/style.css" \
    "$ROOTFS/etc/skel/.config/waybar/style.css"

install -Dm644 \
    "$REPO_ROOT/defaults/foot/foot.ini" \
    "$ROOTFS/etc/skel/.config/foot/foot.ini"

# ---------------------------------------------------------------------------
# User
# ---------------------------------------------------------------------------

log "configuring BGOS user"

if ! grep -q '^bgos:' "$ROOTFS/etc/passwd"; then
    groupadd -R "$ROOTFS" -g 1000 bgos 2>/dev/null || true

    useradd -R "$ROOTFS" \
        -u 1000 \
        -g 1000 \
        -d /home/bgos \
        -s /bin/bash \
        bgos 2>/dev/null || true
fi

# BGOS desktop user is passwordless for the automatic tty1 login.
passwd -R "$(readlink -f "$ROOTFS")" -d bgos

mkdir -p "$ROOTFS/home/bgos"
install -Dm644 \
    "$REPO_ROOT/defaults/sway/config" \
    "$ROOTFS/home/bgos/.config/sway/config"
install -Dm644 \
    "$REPO_ROOT/defaults/waybar/config.jsonc" \
    "$ROOTFS/home/bgos/.config/waybar/config.jsonc"
install -Dm644 \
    "$REPO_ROOT/defaults/waybar/style.css" \
    "$ROOTFS/home/bgos/.config/waybar/style.css"
install -Dm644 \
    "$REPO_ROOT/defaults/foot/foot.ini" \
    "$ROOTFS/home/bgos/.config/foot/foot.ini"
chown 1000:1000 "$ROOTFS/home/bgos"
chown -R 1000:1000 "$ROOTFS/home/bgos/.config"
cat > "$ROOTFS/home/bgos/.profile" <<'EOF'
export XDG_RUNTIME_DIR=/run/user/1000
EOF

chown 1000:1000 "$ROOTFS/home/bgos/.profile"
chmod 644 "$ROOTFS/home/bgos/.profile"
chmod 755 "$ROOTFS/home/bgos"

cat > "$ROOTFS/home/bgos/.bash_profile" <<'EOF'

export XDG_RUNTIME_DIR=/run/user/1000
export LIBSEAT_BACKEND=seatd

if [ "$(tty 2>/dev/null)" = "/dev/tty1" ] &&
   [ -z "${WAYLAND_DISPLAY:-}" ] &&
   [ -z "${DISPLAY:-}" ]; then
    dbus-run-session -- env \
        XDG_RUNTIME_DIR=/run/user/1000 \
        LIBSEAT_BACKEND=seatd \
        sway -d > "$HOME/.sway.log" 2>&1
fi
EOF

# ---------------------------------------------------------------------------
# TTY1 autologin
# ---------------------------------------------------------------------------
log "configuring tty1 autologin"

# Enable D-Bus and seatd for the BGOS desktop session. The desktop user needs
# video for DRM devices and audio for direct PulseAudio device access.
RUNSVDIR="$ROOTFS/etc/runit/runsvdir/default"
[ -d "$RUNSVDIR" ] || die "runit default service directory missing: $RUNSVDIR"

if [ -d "$ROOTFS/etc/sv/dbus" ]; then
    ln -snf /etc/sv/dbus "$RUNSVDIR/dbus"
else
    die "dbus service directory missing"
fi

if [ -d "$ROOTFS/etc/sv/seatd" ]; then
    ln -snf /etc/sv/seatd "$RUNSVDIR/seatd"
else
    die "seatd service directory missing"
fi

usermod -R "$ROOTFS" -a -G _seatd,video,audio bgos

rm -rf "$ROOTFS/etc/sv/agetty-tty1"

mkdir -p "$ROOTFS/etc/sv/agetty-tty1"

cat > "$ROOTFS/etc/sv/agetty-tty1/run" <<'EOF'
#!/bin/sh

# Wait until seatd is actually ready before allowing the desktop login.
i=0
while [ ! -S /run/seatd.sock ] && [ "$i" -lt 50 ]; do
    sleep 0.1
    i=$((i + 1))
done

mkdir -p /run/user/1000
chown 1000:1000 /run/user/1000
chmod 700 /run/user/1000

exec agetty --noclear --autologin bgos tty1 linux
EOF

chmod 755 "$ROOTFS/etc/sv/agetty-tty1/run"
