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
chown 1000:1000 "$ROOTFS/home/bgos"
chmod 755 "$ROOTFS/home/bgos"

# ---------------------------------------------------------------------------
# TTY1 autologin
# ---------------------------------------------------------------------------
log "configuring tty1 autologin"

rm -rf "$ROOTFS/etc/sv/agetty-tty1"

mkdir -p "$ROOTFS/etc/sv/agetty-tty1"

cat > "$ROOTFS/etc/sv/agetty-tty1/run" <<'EOF'
#!/bin/sh
exec agetty --noclear --autologin bgos tty1 linux
EOF

chmod 755 "$ROOTFS/etc/sv/agetty-tty1/run"