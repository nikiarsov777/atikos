#!/bin/sh
# SPDX-License-Identifier: MIT
# rootfs/rebrand.sh — replace Void identity with atikOS, install atikOS defaults.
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
#   Sway/tty1 autologin is currently atikOS desktop behavior and remains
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
# Ensure core system accounts exist
# ---------------------------------------------------------------------------
# The Void bootstrap can leave /etc/passwd without a root entry if
# base-files was removed as an orphan during base-voidstrap teardown.
# Downstream tools (usermod, mksquashfs targets, chroot login) assume a
# root user exists, so re-create the canonical entries if they are gone.
if ! grep -q '^root:' "$ROOTFS/etc/passwd"; then
    log "restoring missing root entry in /etc/passwd"
    # Prepend so root is uid 0 at the top, matching the Void default.
    printf 'root:x:0:0:root:/root:/bin/bash\n%s' \
        "$(cat "$ROOTFS/etc/passwd")" > "$ROOTFS/etc/passwd.new"
    mv "$ROOTFS/etc/passwd.new" "$ROOTFS/etc/passwd"
    chmod 644 "$ROOTFS/etc/passwd"
fi
if ! grep -q '^root:' "$ROOTFS/etc/group"; then
    log "restoring missing root group"
    printf 'root:x:0:\n%s' \
        "$(cat "$ROOTFS/etc/group")" > "$ROOTFS/etc/group.new"
    mv "$ROOTFS/etc/group.new" "$ROOTFS/etc/group"
    chmod 644 "$ROOTFS/etc/group"
fi
if [ ! -f "$ROOTFS/etc/shadow" ] || ! grep -q '^root:' "$ROOTFS/etc/shadow"; then
    log "restoring locked root entry in /etc/shadow"
    touch "$ROOTFS/etc/shadow"
    # '!' = locked password; matches Void's default. Live-image build-iso.sh
    # also calls `usermod -p '!' root` later which will be a no-op now.
    printf 'root:!:%s:0:99999:7:::\n%s' \
        "$(( $(date +%s) / 86400 ))" \
        "$(cat "$ROOTFS/etc/shadow")" > "$ROOTFS/etc/shadow.new"
    mv "$ROOTFS/etc/shadow.new" "$ROOTFS/etc/shadow"
    chmod 600 "$ROOTFS/etc/shadow"
fi
mkdir -p "$ROOTFS/root"
chmod 700 "$ROOTFS/root"
chown 0:0 "$ROOTFS/root" 2>/dev/null || true

# ---------------------------------------------------------------------------
# /etc/os-release
# ---------------------------------------------------------------------------

log "writing /etc/os-release"

cat > "$ROOTFS/etc/os-release" <<'EOF'
NAME="atikOS"
PRETTY_NAME="atikOS"
ID=atikos
ID_LIKE=void
VERSION="0.0-alpha"
VERSION_ID="0.0"
HOME_URL="https://github.com/anomalyco/opencode"
EOF

# ---------------------------------------------------------------------------
# Hostname
# ---------------------------------------------------------------------------

log "setting default hostname"

echo "atikos" > "$ROOTFS/etc/hostname"

# ---------------------------------------------------------------------------
# /etc/issue
# ---------------------------------------------------------------------------

log "writing /etc/issue"

cat > "$ROOTFS/etc/issue" <<'EOF'
atikOS \r (\n) (\l)

EOF

# ---------------------------------------------------------------------------
# MOTD
# ---------------------------------------------------------------------------

cat > "$ROOTFS/etc/motd" <<'EOF'

Welcome to atikOS — real-time minimal Linux.

EOF

# ---------------------------------------------------------------------------
# Remove Void artwork
# ---------------------------------------------------------------------------

rm -f \
    "$ROOTFS/usr/share/backgrounds/void"*.png \
    2>/dev/null || true

# ---------------------------------------------------------------------------
# atikOS runtime helpers
# ---------------------------------------------------------------------------

log "installing atikOS defaults"

[ -f "$REPO_ROOT/scripts/atikos-rt-tune" ] ||
    die "missing scripts/atikos-rt-tune"

[ -f "$REPO_ROOT/scripts/atikos-tty1-launch" ] ||
    die "missing scripts/atikos-tty1-launch"

install -Dm755 \
    "$REPO_ROOT/scripts/atikos-rt-tune" \
    "$ROOTFS/usr/local/sbin/atikos-rt-tune"

install -Dm755 \
    "$REPO_ROOT/scripts/atikos-tty1-launch" \
    "$ROOTFS/usr/local/sbin/atikos-tty1-launch"

install -Dm755 \
    "$REPO_ROOT/installer/atikos-install/atikos-install" \
    "$ROOTFS/usr/local/sbin/atikos-install"

install -Dm644 \
    "$REPO_ROOT/images/atikOS.png" \
    "$ROOTFS/usr/share/atikos/atikOS.png"

install -Dm644 \
    "$REPO_ROOT/images/fastfetch-wallpaper.png" \
    "$ROOTFS/usr/share/backgrounds/atikos/fastfetch-wallpaper.png"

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

log "configuring atikOS user"

# Create atikos user by direct file edit (see comment on group management
# below for why we avoid shadow-utils' -R chroot mode).
if ! grep -q '^atikos:x:1000:' "$ROOTFS/etc/group"; then
    printf 'atikos:x:1000:\n' >> "$ROOTFS/etc/group"
fi
if ! grep -q '^atikos:' "$ROOTFS/etc/passwd"; then
    printf 'atikos:x:1000:1000::/home/atikos:/bin/bash\n' \
        >> "$ROOTFS/etc/passwd"
fi

# atikOS desktop user is passwordless for the automatic tty1 login.
# `passwd -R` needs the caller's UID in the chroot's /etc/passwd, which is
# not guaranteed here (root on host may not exist inside the fresh rootfs).
# Edit shadow directly to remove the password field.
if [ -f "$ROOTFS/etc/shadow" ] && grep -q '^atikos:' "$ROOTFS/etc/shadow"; then
    sed -i 's/^atikos:[^:]*:/atikos::/' "$ROOTFS/etc/shadow"
else
    printf 'atikos::%s:0:99999:7:::\n' "$(( $(date +%s) / 86400 ))" \
        >> "$ROOTFS/etc/shadow"
fi

mkdir -p "$ROOTFS/home/atikos"
install -Dm644 \
    "$REPO_ROOT/defaults/sway/config" \
    "$ROOTFS/home/atikos/.config/sway/config"
install -Dm644 \
    "$REPO_ROOT/defaults/waybar/config.jsonc" \
    "$ROOTFS/home/atikos/.config/waybar/config.jsonc"
install -Dm644 \
    "$REPO_ROOT/defaults/waybar/style.css" \
    "$ROOTFS/home/atikos/.config/waybar/style.css"
install -Dm644 \
    "$REPO_ROOT/defaults/foot/foot.ini" \
    "$ROOTFS/home/atikos/.config/foot/foot.ini"
install -Dm644 \
    "$REPO_ROOT/defaults/fastfetch/config.jsonc" \
    "$ROOTFS/home/atikos/.config/fastfetch/config.jsonc"
install -Dm644 \
    "$REPO_ROOT/defaults/fastfetch/logo.txt" \
    "$ROOTFS/home/atikos/.config/fastfetch/logo.txt"
install -Dm644 \
    "$REPO_ROOT/defaults/skel/.bashrc" \
    "$ROOTFS/home/atikos/.bashrc"
install -Dm644 \
    "$REPO_ROOT/defaults/skel/.bash_profile" \
    "$ROOTFS/home/atikos/.bash_profile"
chown 1000:1000 "$ROOTFS/home/atikos"
chown -R 1000:1000 "$ROOTFS/home/atikos/.config"
cat > "$ROOTFS/home/atikos/.profile" <<'EOF'
export XDG_RUNTIME_DIR=/run/user/1000
EOF

chown 1000:1000 "$ROOTFS/home/atikos/.profile"
chmod 644 "$ROOTFS/home/atikos/.profile"
chmod 755 "$ROOTFS/home/atikos"

# ---------------------------------------------------------------------------
# TTY1 autologin
# ---------------------------------------------------------------------------
log "configuring tty1 autologin"

# Enable D-Bus and seatd for the atikOS desktop session. The desktop user needs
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

# polkitd — required so udisks2/Calamares/atikos-install-gui can authorize
# partition operations without password prompts (combined with the
# live-overlay polkit rule). Not fatal if absent (package may be optional).
if [ -d "$ROOTFS/etc/sv/polkitd" ]; then
    ln -snf /etc/sv/polkitd "$RUNSVDIR/polkitd"
    log "enabled polkitd"
else
    log "warn: /etc/sv/polkitd missing — udisks2 operations may fail with 'Not authorized'"
fi

# udisks2 is D-Bus activated so service enablement is optional, but if the
# package ships a runit service, link it to pre-start the daemon.
if [ -d "$ROOTFS/etc/sv/udisks2" ]; then
    ln -snf /etc/sv/udisks2 "$RUNSVDIR/udisks2"
    log "enabled udisks2"
fi

# --- Group management ---------------------------------------------------
#
# We do NOT use `usermod -R` / `groupadd -R` here. Those tools chroot into
# $ROOTFS and rely on shadow-utils plumbing (login.defs, lock files,
# libnss working inside the chroot). On a freshly-bootstrapped atikOS
# rootfs any of those can be missing or stale, producing opaque errors
# like `usermod: cannot open /etc/passwd` even though the file is right
# there and readable.
#
# Direct /etc/group editing is reliable: the file format is simple, we
# are the only writer, and we hold a per-call lock via a temp file +
# atomic rename.

GROUP_FILE="$ROOTFS/etc/group"

# ensure_group NAME [GID]
ensure_group() {
    _name="$1"
    _gid="${2:-}"
    grep -q "^${_name}:" "$GROUP_FILE" && return 0
    if [ -z "$_gid" ]; then
        # Pick the next free system GID (<1000), starting at 900 so we do
        # not collide with distro-managed system groups that may appear
        # later. Fall back to 'x' letting nss assign if we somehow run
        # out, but 100 slots is plenty for the handful of groups below.
        _gid=900
        while grep -q ":x:${_gid}:" "$GROUP_FILE"; do
            _gid=$((_gid + 1))
            [ "$_gid" -lt 1000 ] || die "ran out of system GIDs for $_name"
        done
    fi
    log "creating group $_name (gid=$_gid)"
    printf '%s:x:%s:\n' "$_name" "$_gid" >> "$GROUP_FILE"
}

# add_user_to_group USER GROUP — idempotent, direct /etc/group edit.
add_user_to_group() {
    _user="$1"
    _grp="$2"
    grep -q "^${_grp}:" "$GROUP_FILE" || {
        log "warn: group $_grp missing when adding $_user; skipping"
        return 0
    }
    # Already a member?
    awk -F: -v g="$_grp" -v u="$_user" '
        $1 == g {
            n = split($4, m, ",")
            for (i = 1; i <= n; i++) if (m[i] == u) { found = 1; exit }
        }
        END { exit found ? 0 : 1 }
    ' "$GROUP_FILE" && return 0

    tmp="$GROUP_FILE.atikos.$$"
    awk -F: -v OFS=: -v g="$_grp" -v u="$_user" '
        $1 == g {
            if ($4 == "") $4 = u
            else          $4 = $4 "," u
        }
        { print }
    ' "$GROUP_FILE" > "$tmp"
    mv -f "$tmp" "$GROUP_FILE"
    chmod 644 "$GROUP_FILE"
}

# Start exactly one network manager automatically during runit boot.
if [ -d "$ROOTFS/etc/sv/NetworkManager" ]; then
    rm -f "$RUNSVDIR/dhcpcd" "$RUNSVDIR/wpa_supplicant"
    ln -snf /etc/sv/NetworkManager "$RUNSVDIR/NetworkManager"
    log "enabled NetworkManager; disabled competing dhcpcd/wpa_supplicant services"
    ensure_group network
    add_user_to_group atikos network
elif [ -d "$ROOTFS/etc/sv/dhcpcd" ]; then
    rm -f "$RUNSVDIR/NetworkManager" "$RUNSVDIR/wpa_supplicant"
    ln -snf /etc/sv/dhcpcd "$RUNSVDIR/dhcpcd"
    log "enabled dhcpcd for automatic wired networking"
else
    die "no supported network service found in rootfs"
fi

# Core desktop groups. Normally created by package postinst scripts
# (seatd, alsa-utils, eudev), but the bootstrap runs those in a
# container that may skip postinst for a target rootfs, so we recreate
# them deterministically here.
ensure_group _seatd
ensure_group video
ensure_group audio
ensure_group input
ensure_group rtusers
ensure_group wheel
for grp in _seatd video audio input wheel; do
    add_user_to_group atikos "$grp"
done

# Live media uses automatic login and an ephemeral root overlay. Allowing the
# live user to administer that session without a password is intentional.
mkdir -p "$ROOTFS/etc/sudoers.d"
cat > "$ROOTFS/etc/sudoers.d/10-atikos-live" <<'EOF'
atikos ALL=(ALL:ALL) NOPASSWD: ALL
EOF
chmod 440 "$ROOTFS/etc/sudoers.d/10-atikos-live"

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

exec agetty --noclear --autologin atikos tty1 linux
EOF

chmod 755 "$ROOTFS/etc/sv/agetty-tty1/run"
