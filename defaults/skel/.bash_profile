# BGOS default .bash_profile
# SPDX-License-Identifier: MIT
#
# On tty1: auto-launch Sway.
# On other TTYs / serial: interactive bash only.

# Source .bashrc for interactive shells
[ -f "$HOME/.bashrc" ] && . "$HOME/.bashrc"

# XDG_RUNTIME_DIR fallback (in case elogind/pam_rundir not active).
# Sway + wlroots require this. Fallback to /run/user/<uid> created here.
if [ -z "${XDG_RUNTIME_DIR:-}" ]; then
    export XDG_RUNTIME_DIR="/run/user/$(id -u)"
    if [ ! -d "$XDG_RUNTIME_DIR" ]; then
        mkdir -p "$XDG_RUNTIME_DIR" 2>/dev/null || true
        chmod 0700 "$XDG_RUNTIME_DIR" 2>/dev/null || true
    fi
fi

# Auto-start Sway on tty1 only
if [ -z "${WAYLAND_DISPLAY:-}" ] && [ "$(tty)" = "/dev/tty1" ]; then
    export XDG_SESSION_TYPE=wayland
    export XDG_CURRENT_DESKTOP=sway
    # libseat backend: force seatd (не логично да avala на builtin, което иска root)
    export LIBSEAT_BACKEND=seatd
    # Keep the login shell if Sway exits, and capture its diagnostics.
    sway -d > "$HOME/.sway.log" 2>&1
fi
