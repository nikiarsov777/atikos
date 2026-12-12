# mklive — atikOS Live ISO builder

Форк на подходи от `void-mklive`, свит до нуждите на atikOS.

## Пайплайн

```
./build.sh
    ├── kernel/build.sh → verified Linux + PREEMPT_RT build
    ├── rootfs/bootstrap.sh (INCLUDE_DESKTOP=1)
    ├── kernel/install-kernel.sh → rootfs boot files and modules
    └── mklive/build-iso.sh
        ├── Live overlay and SquashFS
        ├── Limine and the Live and installed initramfs files
        └── xorriso → build/atikos-live.iso
    │
    ▼
dd → USB stick → bare-metal boot
```

## Файлове

| Path | Purpose |
|---|---|
| `build-iso.sh` | Packages the prepared rootfs and matching kernel into an ISO |
| `initramfs/build.sh` | Сглобява busybox-based CPIO initramfs |
| `initramfs/init` | PID 1 в initramfs — mount squashfs + overlay + switch_root |
| `limine/limine.conf` | Bootloader config (generation-aware skeleton) |
| `limine/install-limine.sh` | Stage Limine binaries в ISO tree |
| `live-overlay/` | Файлове specific за live session (motd, hostname) |

## Изисквания на host

- `gpgv` verifies Linux and RT signatures using the checked-in keyrings.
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

- `atikos.live=1` — initramfs влиза в live mode (tmpfs overlay)
- `root=live:LABEL=ATIKOS_LIVE` — initramfs търси USB/CD по label
- Без `atikos.live=` → normal installed mode (виж `docs/GENERATIONS.md`)

## Status

M5 in progress. Виж `docs/M5.md`.

The Live initramfs embeds SHA-256 digests for the SquashFS and the files
copied to disk by the installer. It checks them before using a candidate
device. This check relies on the authenticity of the booted initramfs.

## Статус при стартиране

Limine показва зареждането на ядрото и initramfs. При стандартно Live
стартиране конзолата показва откриването на устройства, опитите за намиране
на носителя, проверката на SHA-256, подготовката на файловата система и
старта на услугите. Броячът показва изминали секунди от началото на
проверката. Ранните съобщения са на английски за съвместимост с конзоли
без кирилица. За тест на проверката изпълнете `sh mklive/test-status.sh`.
