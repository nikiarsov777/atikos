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

install -Dm755 \
    "$REPO_ROOT/installer/bgos-install/bgos-install" \
    "$ROOTFS/usr/local/sbin/bgos-install"

install -Dm644 \
    "$REPO_ROOT/images/BGOS.png" \
    "$ROOTFS/usr/share/bgos/BGOS.png"

install -Dm644 \
    "$REPO_ROOT/images/fastfetch-wallpaper.png" \
    "$ROOTFS/usr/share/backgrounds/bgos/fastfetch-wallpaper.png"

# ---------------------------------------------------------------------------
# Desktop defaults
# ---------------------------------------------------------------------------

log "installing desktop skeleton"

mkdir -p \
    "$ROOTFS/etc/skel/.config/sway" \
    "$ROOTFS/etc/skel/.config/waybar" \
    "$ROOTFS/etc/skel/.config/foot" \
    "$ROOTFS/etc/skel/.config/fastfetch"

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
install -Dm644 \
    "$REPO_ROOT/defaults/fastfetch/config.jsonc" \
    "$ROOTFS/etc/skel/.config/fastfetch/config.jsonc"
install -Dm644 \
    "$REPO_ROOT/defaults/fastfetch/logo.txt" \
    "$ROOTFS/etc/skel/.config/fastfetch/logo.txt"
install -Dm644 \
    "$REPO_ROOT/defaults/skel/.bashrc" \
    "$ROOTFS/etc/skel/.bashrc"
install -Dm644 \
    "$REPO_ROOT/defaults/skel/.bash_profile" \
    "$ROOTFS/etc/skel/.bash_profile"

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
install -Dm644 \
    "$REPO_ROOT/defaults/fastfetch/config.jsonc" \
    "$ROOTFS/home/bgos/.config/fastfetch/config.jsonc"
install -Dm644 \
    "$REPO_ROOT/defaults/fastfetch/logo.txt" \
    "$ROOTFS/home/bgos/.config/fastfetch/logo.txt"
install -Dm644 \
    "$REPO_ROOT/defaults/skel/.bashrc" \
    "$ROOTFS/home/bgos/.bashrc"
install -Dm644 \
    "$REPO_ROOT/defaults/skel/.bash_profile" \
    "$ROOTFS/home/bgos/.bash_profile"
chown 1000:1000 "$ROOTFS/home/bgos"
chown -R 1000:1000 "$ROOTFS/home/bgos/.config"
cat > "$ROOTFS/home/bgos/.profile" <<'EOF'
export XDG_RUNTIME_DIR=/run/user/1000
EOF

chown 1000:1000 "$ROOTFS/home/bgos/.profile"
chmod 644 "$ROOTFS/home/bgos/.profile"
chmod 755 "$ROOTFS/home/bgos"

# ---------------------------------------------------------------------------
# TTY1 autologin
# ---------------------------------------------------------------------------
log "configuring tty1 autologin"

# Enable D-Bus and seatd for the BGOS desktop session. The desktop user needs
# video for DRM devices and audio for direct PulseAudio device access.
RUNSVDIR="$ROOTFS/etc/runit/runsvdir/default"
[ -d "$RUNSVDIR" ] || die "runit default service directory missing: $RUNSVDIR"
/bin/sh "$REPO_ROOT/ports/install-rootfs.sh" "$ROOTFS"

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

# Start exactly one network manager automatically during runit boot.
if [ -d "$ROOTFS/etc/sv/NetworkManager" ]; then
    rm -f "$RUNSVDIR/dhcpcd" "$RUNSVDIR/wpa_supplicant"
    ln -snf /etc/sv/NetworkManager "$RUNSVDIR/NetworkManager"
    log "enabled NetworkManager; disabled competing dhcpcd/wpa_supplicant services"
    if ! grep -q '^network:' "$ROOTFS/etc/group"; then
        groupadd -R "$ROOTFS" network
    fi
    usermod -R "$ROOTFS" -a -G network bgos
elif [ -d "$ROOTFS/etc/sv/dhcpcd" ]; then
    rm -f "$RUNSVDIR/NetworkManager" "$RUNSVDIR/wpa_supplicant"
    ln -snf /etc/sv/dhcpcd "$RUNSVDIR/dhcpcd"
    log "enabled dhcpcd for automatic wired networking"
else
    die "no supported network service found in rootfs"
fi

usermod -R "$ROOTFS" -a -G _seatd,video,audio bgos
if ! grep -q '^wheel:' "$ROOTFS/etc/group"; then
    groupadd -R "$ROOTFS" wheel
fi
usermod -R "$ROOTFS" -a -G wheel bgos

# Live media uses automatic login and an ephemeral root overlay. Allowing the
# live user to administer that session without a password is intentional.
mkdir -p "$ROOTFS/etc/sudoers.d"
cat > "$ROOTFS/etc/sudoers.d/10-bgos-live" <<'EOF'
bgos ALL=(ALL:ALL) NOPASSWD: ALL
EOF
chmod 440 "$ROOTFS/etc/sudoers.d/10-bgos-live"

SUDOERS="$ROOTFS/etc/sudoers"
[ -f "$SUDOERS" ] || : > "$SUDOERS"
if ! grep -Eq '^[#@]includedir[[:space:]]+/etc/sudoers\.d([[:space:]]|$)' "$SUDOERS"; then
    printf '\n@includedir /etc/sudoers.d\n' >> "$SUDOERS"
fi
chmod 440 "$SUDOERS"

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
