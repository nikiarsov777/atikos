# BGOS default .bash_profile
# SPDX-License-Identifier: MIT
#
# Keep the login shell for non-graphical TTYs and foot terminals.
export XDG_RUNTIME_DIR=/run/user/1000
export LIBSEAT_BACKEND=seatd
export XCURSOR_THEME=Adwaita
export XCURSOR_SIZE=24
export WLR_NO_HARDWARE_CURSORS=1

if [ "$(tty 2>/dev/null)" = "/dev/tty1" ] &&
   [ -z "${WAYLAND_DISPLAY:-}" ] &&
   [ -z "${DISPLAY:-}" ]; then
    dbus-run-session -- env \
        XDG_RUNTIME_DIR=/run/user/1000 \
        LIBSEAT_BACKEND=seatd \
        WLR_NO_HARDWARE_CURSORS=1 \
        sway -d > "$HOME/.sway.log" 2>&1
else
    [ -f "$HOME/.bashrc" ] && . "$HOME/.bashrc"
fi
