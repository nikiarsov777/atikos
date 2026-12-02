# BGOS default .bash_profile
# SPDX-License-Identifier: MIT
#
# Keep the login shell for non-graphical TTYs and foot terminals.
export XDG_RUNTIME_DIR=/run/user/1000
export LIBSEAT_BACKEND=seatd
export XCURSOR_THEME=Adwaita
export XCURSOR_SIZE=24
export WLR_NO_HARDWARE_CURSORS=1
# Some older Nouveau GPUs cannot initialize wlroots' EGL/DRI2 renderer.
# Pixman renders in software while keeping Sway on the DRM output backend.
export WLR_RENDERER=pixman
# QEMU virtio reports atomic page flips as busy; only that device uses legacy DRM.
for drm_vendor in /sys/class/drm/card*-device/vendor; do
    [ -r "$drm_vendor" ] || continue
    if [ "$(cat "$drm_vendor" 2>/dev/null)" = "0x1af4" ]; then
        export WLR_DRM_NO_ATOMIC=1
        break
    fi
done

if [ "$(tty 2>/dev/null)" = "/dev/tty1" ] &&
   [ -z "${WAYLAND_DISPLAY:-}" ] &&
   [ -z "${DISPLAY:-}" ]; then
    dbus-run-session -- env \
        XDG_RUNTIME_DIR=/run/user/1000 \
        LIBSEAT_BACKEND=seatd \
        WLR_NO_HARDWARE_CURSORS=1 \
        WLR_RENDERER=pixman \
        sway -d > "$HOME/.sway.log" 2>&1
else
    [ -f "$HOME/.bashrc" ] && . "$HOME/.bashrc"
fi
