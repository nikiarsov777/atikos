# mklive — BGOS Live ISO builder

Форк на подходи от `void-mklive`, свит до нуждите на BGOS.

## Пайплайн

```
rootfs/bootstrap.sh (INCLUDE_DESKTOP=1)
    │
    ▼
mklive/build-iso.sh
    ├── inject live-overlay/ в rootfs
    ├── install kernel + modules
    ├── mksquashfs → build/rootfs.squashfs
    ├── mklive/initramfs/build.sh → build/initramfs.img
    ├── mklive/limine/install-limine.sh → stage ISO tree
    └── xorriso → build/bgos-live.iso
    │
    ▼
dd → USB stick → bare-metal boot
```

## Файлове

| Path | Purpose |
|---|---|
| `build-iso.sh` | Orchestrator; single entry point |
| `initramfs/build.sh` | Сглобява busybox-based CPIO initramfs |
| `initramfs/init` | PID 1 в initramfs — mount squashfs + overlay + switch_root |
| `limine/limine.conf` | Bootloader config (generation-aware skeleton) |
| `limine/install-limine.sh` | Stage Limine binaries в ISO tree |
| `live-overlay/` | Файлове specific за live session (motd, hostname) |

## Изисквания на host

- `xorriso`, `mksquashfs` (squashfs-tools), `mkfs.vfat` (dosfstools)
- Void `busybox-static` (за initramfs) — идва от rootfs build
- Limine — идва от rootfs (`runtime.list`)
- `sudo` — за mount loop и rootfs операции

## Kernel deps (fragments)

- `CONFIG_SQUASHFS=y`, `CONFIG_SQUASHFS_ZSTD=y`
- `CONFIG_OVERLAY_FS=y`
- `CONFIG_BLK_DEV_LOOP=y` (builtin, not module)
- `CONFIG_ISO9660_FS=y`, `CONFIG_JOLIET=y`
- `CONFIG_USB_STORAGE`, `CONFIG_USB_UAS` (USB boot)
- `CONFIG_EFI_STUB=y` (UEFI — вече в `uefi.config`)

## cmdline conventions

- `bgos.live=1` — initramfs влиза в live mode (tmpfs overlay)
- `root=live:LABEL=BGOS_LIVE` — initramfs търси USB/CD по label
- Без `bgos.live=` → normal installed mode (виж `docs/GENERATIONS.md`)

## Status

M5 in progress. Виж `docs/M5.md`.
