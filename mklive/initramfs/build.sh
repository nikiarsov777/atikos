# ---------- 4. Kernel modules ----------
KMOD_DIR=""
if [ -d "$ROOTFS/lib/modules" ]; then
    KMOD_DIR="$(find "$ROOTFS/lib/modules" -maxdepth 1 -mindepth 1 -type d | head -1)"
fi

if [ -n "$KMOD_DIR" ] && [ -d "$KMOD_DIR" ]; then
    KVER="$(basename "$KMOD_DIR")"

    log "including kernel modules from $KVER"

    mkdir -p "$STAGING/lib/modules/$KVER"

    # Keep a small but complete safety net for modules that may be =m.
    for subdir in \
        kernel/fs \
        kernel/drivers/block \
        kernel/drivers/ata \
        kernel/drivers/scsi \
        kernel/drivers/usb \
        kernel/drivers/virtio
    do
        if [ -d "$KMOD_DIR/$subdir" ]; then
            mkdir -p "$STAGING/lib/modules/$KVER/$subdir"
            cp -a "$KMOD_DIR/$subdir/." \
                "$STAGING/lib/modules/$KVER/$subdir/" \
                2>/dev/null || true
        fi
    done

    # Module dependency metadata.
    for f in \
        modules.dep \
        modules.alias \
        modules.builtin \
        modules.order \
        modules.symbols
    do
        [ -f "$KMOD_DIR/$f" ] &&
            cp "$KMOD_DIR/$f" "$STAGING/lib/modules/$KVER/"
    done
fi