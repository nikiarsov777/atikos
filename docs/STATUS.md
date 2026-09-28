# BGOS — Current Status

*Last updated: 2026-09-28*

## Progress

| M | Deliverable | Tag | Status |
|---|---|---|---|
| M0 | Repo scaffold, CLAUDE.md, LICENSE | — | ✅ |
| M1 | RT kernel builds + boots в QEMU | `v0.0.1-m1` | ✅ |
| M2 | Минимален rootfs, runit init, shell login | `v0.0.2-m2` | ✅ |
| M3 | Sway + Waybar сесия работи | — | 🔜 next |
| M4 | XBPS форк + локален repo build | — | pending |
| M5 | Live ISO (Limine) в QEMU + metal | — | pending |
| M6 | TUI installer (bgos-install) | — | pending |
| M7 | Calamares интеграция | — | pending |
| M8 | RT tuning + cyclictest < 1ms | — | pending |
| M9 | Alpha release | — | pending |

## What works today

- **Kernel:** Linux 6.12.111 + PREEMPT_RT rt21, x86_64
  - `PREEMPT_RT=y` verified (`uname -a` shows `PREEMPT_RT`, `/sys/kernel/realtime=1`)
  - Fragment-based config: `base, x86_64, uefi, rt, storage, net, drm, security`
  - Profiles: `generic` (acceptance), `qemu` (dev/CI)
  - Snapshot audit via `regenerate-snapshots.sh` / `verify-snapshots.sh`
  - Sizes: 11 MB bzImage, 56 MB modules (qemu profile)
- **QEMU regression bench:** `qemu-bench.sh`, avg-based (max is noisy)
  - Baseline: `avg=2µs, max=94µs` on dev host (Debian 6.18, KVM)
  - Baseline file: `kernel/qemu/baseline.json` (marked `reference_hardware: false`)
- **Rootfs:** 328 MB Void glibc bootstrap, BGOS-rebranded
  - Built via `rootfs/bootstrap.sh` (docker + Void image as XBPS host)
  - runit init works; agetty → bash shell in QEMU (PAM bypass for dev)
  - `/etc/os-release`, `/etc/issue`, MOTD → BGOS
  - RT limits in `/etc/security/limits.d/rt.conf`
  - `bgos-rt-tune` installed in `/usr/local/sbin/`
  - Sway/Waybar/foot defaults in `/etc/skel/.config/` (not tested yet)
- **Disk image:** `rootfs/mkimage.sh` builds raw ext4; `qemu-boot.sh` boots

## Repo layout

```
kernel/
├── build.sh                    profile-driven, assertions, snapshot diff
├── qemu-test.sh                interactive busybox initramfs boot
├── qemu-bench.sh               cyclictest + baseline compare (avg-based)
├── install-kernel.sh           bzImage + modules_install → rootfs
├── regenerate-snapshots.sh     rebuild all profiles, dump resolved .config
├── verify-snapshots.sh         CI drift check
├── config/
│   ├── fragments/              source of truth (Kconfig snippets)
│   │   └── profiles/{generic,qemu}.config
│   └── snapshots/6.12.111-rt21/   audit trail
├── qemu/
│   ├── baseline.json           dev-qemu baseline
│   └── cyclictest-reference.txt
└── patches/                    empty (no custom kernel patches yet)

rootfs/
├── bootstrap.sh                Void→BGOS via docker
├── rebrand.sh                  identity + defaults + autologin
├── mkimage.sh                  raw ext4 image (loop mount)
└── qemu-boot.sh                direct kernel boot, snapshot=on

packages/base/
├── bootstrap.list              base-voidstrap + xbps
├── runtime.list                POSIX + init + storage + net + boot
├── graphics.list               Wayland stack (opt-in)
├── firmware.list               CPU ucode + WiFi/GPU blobs (opt-in)
└── dev.list                    git/vim/gcc (opt-in)

defaults/
├── sway/config                 keybindings, autostart
├── waybar/{config.jsonc, style.css}
├── foot/foot.ini
└── runit/README.md             (svc definitions come from Void runit-void)

installer/
├── bgos-install/bgos-install   TUI skeleton (M6)
└── calamares/                  empty (M7)

scripts/
└── bgos-rt-tune                runtime latency tuner

docs/
├── HARDWARE-TRACKS.md          three-track model
├── M1.md, M1-qemu-baseline.md, M1-hardware-latency.md
├── M2.md
├── RELEASES.md
└── STATUS.md                   this file

mklive/                         empty (M5)
artwork/                        empty
```

## Full M2 pipeline (repeatable)

```sh
./rootfs/bootstrap.sh                     # docker + Void → build/rootfs (~5min)
sudo ./kernel/install-kernel.sh build/rootfs
sudo ./rootfs/mkimage.sh                  # → build/rootfs.img (2G raw ext4)
./rootfs/qemu-boot.sh                     # boot; drops into bash on ttyS0
```

Exit QEMU: `poweroff` inside guest, or `Ctrl-A x`.

## Design decisions locked

- **Base:** Void Linux (glibc) fork; XBPS repo (М4 = own fork)
- **Init:** runit
- **Compositor:** Sway (wlroots)
- **Terminal/launcher/notify:** foot / fuzzel / mako
- **Bootloader:** Limine (BIOS+UEFI single config); integrated in M5
- **Elevation:** sudo
- **Installer:** own TUI + Calamares GUI (live ISO only)
- **Hardware tracks:** three tiers — Reference Desktop (TBD), RT Reference (TBD), QEMU (deterministic CI)
- **Config:** fragments = source of truth, snapshots = audit artifact
- **Regression signal:** cyclictest avg (max noisy in virt)
- **Kernel dependency injection:** absolute paths (make -C hazard)
- **Dev root login:** agetty exec bash (skip PAM) — installer will fix
- **QEMU boot:** direct kernel + rootfs.img with `snapshot=on` (root-owned img)
- **Tags:** `v0.<Y>.<Z>-m<N>` internal; `alpha-N`/`beta-N`/`1.0.0` public

## Next session — M3 (Sway + Waybar)

### Goals
1. Rebuild rootfs with `INCLUDE_DESKTOP=1 ./rootfs/bootstrap.sh`
2. Enable `seatd` runit service (required for non-root Wayland)
3. Verify Sway starts, Waybar renders, foot opens
4. Autostart from `/etc/skel/.config/sway/config` works

### Prep questions to resolve first
1. **QEMU display:** switch from `-nographic` to `-vga virtio -display gtk` (or sdl). Confirm host has GTK QEMU support.
2. **User account:** M2 boots as root. Sway typically needs non-root user. Create `bgos` user in `rebrand.sh` and add to `_seatd` group?
3. **KMS driver:** in guest we get `virtio-gpu` (`DRM_VIRTIO_GPU=y` already in `drm.config`). Should work out of box with Sway.
4. **Fonts:** JetBrains Mono + Nerd Font symbols in `graphics.list` — confirm Void packages exist under those exact names.

### Likely bugs to hit
- **XDG_RUNTIME_DIR** not set → Sway fails. Add to bash profile via `/etc/profile.d/xdg.sh`.
- **seatd socket permissions** → user not in `_seatd` group.
- **No input devices** in QEMU → need `-device virtio-keyboard,virtio-tablet` or use USB emulation.
- **Font package names** in Void: `font-jetbrains-mono-ttf` (verify), `nerd-fonts-symbols-ttf` (may be `nerd-fonts`).

### First commands next session
```sh
sudo rm -rf build/rootfs
INCLUDE_DESKTOP=1 ./rootfs/bootstrap.sh
sudo ./kernel/install-kernel.sh build/rootfs
# then M3-specific fixes in rebrand.sh: create bgos user, enable seatd, XDG env
sudo ./rootfs/mkimage.sh
qemu-system-x86_64 -m 2G -smp 2 -cpu host -enable-kvm \
    -kernel build/linux-6.12.111/arch/x86/boot/bzImage \
    -drive file=build/rootfs.img,format=raw,if=virtio,snapshot=on \
    -device virtio-vga-gl -display gtk,gl=on \
    -device virtio-keyboard -device virtio-tablet \
    -append "root=/dev/vda rw rootwait quiet"
```

## Open TODOs (post-M3)

- Kernel size slim (localmodconfig on Reference Desktop → M5 prep)
- Identify Reference Desktop hardware (still TBD)
- Identify RT Reference Platform hardware (post-alpha)
- Void `runit-void` `agetty-ttyS0` autologin: proper PAM stack via installer
- Firmware selection logic in installer (per detected CPU/GPU/WiFi)
- Custom Void package fork strategy (M4)
- Own XBPS repo hosting (S3/CDN) — decision pending
- Brand identity: logo, wallpaper, boot splash
- Nerd Font packaging licensing check

## Environment notes

- Dev host: `niki` on Debian 6.18.10+deb14 (trixie/sid), gcc 15.2.0
- Host toolchain installed: gcc make xz curl openssl bison flex libelf-dev dwarves qemu-system-x86 rt-tests docker busybox
- Sudo required for: `install-kernel.sh`, `mkimage.sh`, cleaning root-owned `build/rootfs/` after docker runs
- Docker: works as user (in `docker` group)
- Repo: `/home/niki/Projects/BGOS`, branch `main`
