# BGOS — Current Status

*Last updated: 2026-09-30 (M5 kickoff)*

## Direction change (2026-09-30)

- **M3 QEMU validation deferred** — Sway/Waybar код-complete, но QEMU virtio-gpu debug spiral не струва седмица. Real visual acceptance гейт се мести на M5 metal boot.
- **M4 postponed** — Live ISO ще pull-ва от upstream Void repo pre-alpha. Own XBPS repo work се връща след M5 когато знаем реалния package set.
- **M5 sub-phases:**
  | Sub | Deliverable |
  |---|---|
  | M5.1 | Initramfs skeleton + kernel additions (`BLK_DEV_LOOP=y`, `ISO9660_FS=y`) |
  | M5.2 | Squashfs pipeline + live overlay |
  | M5.3 | Limine integration + hybrid BIOS/UEFI ISO |
  | M5.4 | USB flash + BIOS boot on dev laptop |
  | M5.5 | UEFI boot validation |
  | M5.6 | Bug fixes + docs/M5.md finalise |

## Progress

| M | Deliverable | Tag | Status |
|---|---|---|---|
| M0 | Repo scaffold, CLAUDE.md, LICENSE | — | ✅ |
| M1 | RT kernel builds + boots в QEMU | `v0.0.1-m1` | ✅ |
| M2 | Минимален rootfs, runit init, shell login | `v0.0.2-m2` | ✅ |
| M3 | Sway + Waybar сесия работи | — | ✅ code / ⏸ validation deferred to M5 |
| M4 | XBPS форк + локален repo build | — | postponed (post-M5) |
| M5 | Live ISO (Limine) на bare-metal | — | 🚧 in progress |
| M6 | TUI installer + Generation Phase A (btrfs layout + manifests) | — | pending |
| M7 | Calamares интеграция | — | pending |
| M8 | RT tuning + cyclictest < 1ms | — | pending |
| M9 | Alpha release (ships Generation Phase A) | — | pending |
| M10 | Generation Phase B: `bgos-generation` CLI + rollback + watchdog | — | pending |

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
├── M3.md
├── M5.md
├── GENERATIONS.md              normative spec: rollback contract, layout, CLI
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
- **Filesystem default:** btrfs с BGOS subvolume layout (`@`, `@home`, `@var-log`, `@var-cache`, `@bgos`, `@gen-<id>`)
- **Generation system:** safety rollback, не NixOS reproducibility; per-version co-installable kernels; `/home` никога не rollback-ва; `bgos.*` cmdline namespace reserved. Виж `docs/GENERATIONS.md`.
- **Rollout:** Phase A (layout + manifest) в M6/v0.1; Phase B (пълен rollback) в M10/v1.0; Phase C (transactional) — post-v1, opt-in
- **Config:** fragments = source of truth, snapshots = audit artifact
- **Regression signal:** cyclictest avg (max noisy in virt)
- **Kernel dependency injection:** absolute paths (make -C hazard)
- **Dev root login:** agetty exec bash (skip PAM) — installer will fix
- **QEMU boot:** direct kernel + rootfs.img with `snapshot=on` (root-owned img)
- **Tags:** `v0.<Y>.<Z>-m<N>` internal; `alpha-N`/`beta-N`/`1.0.0` public

## Next session — Продължаваме M5.3 → M5.4 (ISO build → USB boot)

### Къде сме спрели (2026-09-30 EOD)

Целият M5 code е написан:
- `mklive/` дърво: `build-iso.sh`, `initramfs/{init,build.sh}`, `limine/{limine.conf,install-limine.sh}`, `live-overlay/`
- Kernel fragments обновени: `BLK_DEV_LOOP=y`, `ISO9660_FS=y`, `JOLIET=y`, `ZISOFS=y`
- `packages/base/runtime.list` + `busybox` (нужен за initramfs)
- Docs: `docs/M5.md` пълен spec

**Последна грешка която удари:** `mklive/initramfs/build.sh` използваше bash brace expansion `{bin,sbin,...}` което dash не разбира → `mkdir -p` не създаваше директориите → `cp busybox` fail-ваше с "No such file or directory". **Fix е приложен** (явно изброяване на директории в for loop).

**Междинно състояние на rootfs:**
- Юзърът инсталира ръчно `busybox` в `build/rootfs/` през docker (Вариант A) — това вече е там
- Rootfs има вече kernel installed + rebrand приложен (от предишни runs)
- Затова `./mklive/build-iso.sh` при следващ run ще прескочи bootstrap и ще започне директно от Live overlay инжектирането

### Първи команди утре

```sh
# 1. Rebuild kernel (заради новите storage fragments — LOOP=y, ISO9660=y)
./kernel/build.sh -p qemu

# 2. Reinstall kernel в rootfs (defrag след fragment update)
sudo ./kernel/install-kernel.sh build/rootfs

# 3. Build ISO
./mklive/build-iso.sh
#    → build/bgos-live.iso  (~500-800 MB очаквано)

# 4. Flash to USB (внимателно с /dev/sdX!)
lsblk
sudo dd if=build/bgos-live.iso of=/dev/sdX bs=4M status=progress conv=fsync
sync

# 5. Boot USB на dev laptop (disposable target)
```

### Известни рискове за утре (в приоритет)

1. **Void `busybox` linking:** ако е dynamically linked → `initramfs/build.sh` копира glibc + ld-linux. Ако кобиерата не намери правилните пътища → initramfs boot-ва пък fail-ва с missing library. Debug flag: `bgos.debug=1` в Limine menu (влиза shell преди switch_root).

2. **Void `limine` package layout:** предполагаме `/usr/share/limine/` съдържа `limine-bios.sys`, `limine-bios-cd.bin`, `limine-uefi-cd.bin`, `BOOTX64.EFI`. Ако пътищата са различни → `install-limine.sh` fail-ва с ясно съобщение.

3. **initramfs kernel module resolving:** trябва modules.dep да съществува. `install-kernel.sh` вика `depmod` — да се провери.

4. **`limine bios-install`:** hybrid MBR за USB boot; ако не работи автоматично → `sudo limine bios-install build/bgos-live.iso` ръчно след xorriso.

5. **BIOS/UEFI boot на dev laptop:** disable Secure Boot преди boot тест (M5 не поддържа signed shim, planned post-alpha).

### Q за утре (не блокиращи, но добре да имаме предвид)

- Ако Void `limine` package пакетира различно (не в `/usr/share/limine/`) → инсталация от upstream tarball е fallback path
- Persistence overlay опция (BGOS_PERSIST partition) — beta+ scope; не се пипа сега
- След успешен boot: `docs/M5.md` acceptance criteria #7–#16 се валидират ръчно

## Дневна равносметка (2026-09-30)

Огромен ден:
- ✅ Doc-lock на Generation System (safety rollback, btrfs default, phased A/B/C)
- ✅ M3 code (Sway/Waybar stack, bgos user, tty1 launcher, virtio-input)
- ⏸ M3 validation deferred to M5 metal (QEMU debug spiral не си струваше)
- ✅ M4 postponed (post-M5) — временно pull-ваме от upstream Void repo
- ✅ M5 code complete (initramfs + limine + build-iso + docs)
- 🔜 M5.4/M5.5: bare-metal boot тест от USB → истинско valid ac­cep­tance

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

## BGOS engineering backlog

Only guidance that fits BGOS's Linux/Void desktop distribution scope is
included here. Embedded RTOS targets, a custom kernel, and the NexusRT `nrt`
SDK/CLI are outside this project's scope. These follow-up tasks do not change
M5 acceptance criteria or claim the work is implemented.

| When | Task | Concrete outcome |
|---|---|---|
| M3 follow-up / M5 desktop validation | Integrate `vimb` browser | Check Void package availability (or add a BGOS package template if needed), include it in the desktop package set, provide a usable default config/launcher, and verify it opens pages in the Sway session. |
| M5.6 | Record boot/security assumptions | Document Secure Boot being off, debug-shell behavior, trust boundaries in the live boot path, and remaining boot risks in `docs/M5.md`. |
| M6 | Installer failure and disk safety | Define supported targets and partitioning assumptions; validate inputs and destructive-operation guards; document failure/recovery behavior and test install paths on QEMU plus the reference machine. |
| M6 / Generation A | Write down the install contract | Add an ADR for reference hardware, boot flow, partition/subvolume layout, kernel/initramfs placement, and acceptance criteria. Keep the manifest and rollback behavior consistent with `docs/GENERATIONS.md`. |
| M8 | Make RT claims measurable | Record hardware, kernel/profile, CPU/firmware, workload, tool versions, and timing results for idle and loaded runs; distinguish observed maxima from WCET guarantees. |
| M9 | Release security and provenance gate | Define artifact signing and verification, SBOM generation, build provenance, and a release threat model; do not claim secure/production/hard-RT status without the corresponding evidence. Secure Boot remains target-dependent. |
| M10 / Generation B | Specify interrupted updates and recovery | Cover pre-transaction snapshots, failed boots, rollback, kernel/module retention, and interrupted package transactions with explicit tests and documented failure behavior. |
| Post-alpha | Add a scoped security review | Review boot/debug access, privilege boundaries, external inputs, update trust, and optional network services; track findings and release-blocking decisions. |

Cross-cutting rules to apply during those tasks: inspect existing code and
build instructions first; preserve current interfaces and on-disk/boot
contracts unless changes are explicit; state hardware/toolchain gaps; measure
RT claims under recorded conditions; and report only checks that actually
ran. These augment BGOS work practices and do not replace the BGOS architecture
or roadmap in `CLAUDE.md`.

## Environment notes

- Dev host: `niki` on Debian 6.18.10+deb14 (trixie/sid), gcc 15.2.0
- Host toolchain installed: gcc make xz curl openssl bison flex libelf-dev dwarves qemu-system-x86 rt-tests docker busybox
- Sudo required for: `install-kernel.sh`, `mkimage.sh`, cleaning root-owned `build/rootfs/` after docker runs
- Docker: works as user (in `docker` group)
- Repo: `/home/niki/Projects/BGOS`, branch `main`
