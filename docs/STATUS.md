# atikOS — Current Status

*Last updated: 2026-12-11 (milestone status)*

## Progress

| M | Deliverable | Tag | Status |
|---|---|---|---|
| M0 | Repo scaffold, CLAUDE.md, LICENSE | — | ✅ |
| M1 | RT kernel builds + boots в QEMU | `v0.0.1-m1` | ✅ |
| M2 | Минимален rootfs, runit init, shell login | `v0.0.2-m2` | ✅ |
| M3 | Sway + Waybar сесия работи | — | ✅ Завършен |
| M4 | XBPS форк + локален repo build | — | Остава работата по XBPS |
| M5 | Live ISO (Limine) | — | ✅ Завършен |
| M6 | TUI installer + Generation Phase A (btrfs layout + manifests) | — | 🚧 90% готов |
| M7 | Собствен графичен инсталатор на atikOS | — | ✅ Наличен |
| M8 | RT tuning + cyclictest < 1ms | — | Чака |
| M9 | Alpha release (ships Generation Phase A) | — | 🚧 В процес |
| M10 | Generation Phase B: `atikos-generation` CLI + rollback + watchdog | — | pending |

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
- **Rootfs:** 328 MB Void glibc bootstrap, atikOS-rebranded
  - Built via `rootfs/bootstrap.sh` (docker + Void image as XBPS host)
  - runit init works; agetty → bash shell in QEMU (PAM bypass for dev)
  - `/etc/os-release`, `/etc/issue`, MOTD → atikOS
  - RT limits in `/etc/security/limits.d/rt.conf`
  - `atikos-rt-tune` installed in `/usr/local/sbin/`
  - Desktop session: Sway, Waybar and foot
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
├── bootstrap.sh                Void→atikOS via docker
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
├── atikos-install/atikos-install       TUI installer (M6)
└── atikos-install/atikos-install-gui   atikOS graphical installer (M7)

scripts/
└── atikos-rt-tune                runtime latency tuner

docs/
├── HARDWARE-TRACKS.md          three-track model
├── M1.md, M1-qemu-baseline.md, M1-hardware-latency.md
├── M2.md
├── M3.md
├── M5.md
├── GENERATIONS.md              normative spec: rollback contract, layout, CLI
├── RELEASES.md
└── STATUS.md                   this file

mklive/                         live ISO builder, initramfs, Limine, overlay
artwork/                        empty
```

## Full M2 pipeline (repeatable)

```sh
./rootfs/bootstrap.sh                     # docker + Void → build/rootfs (~5min)
./kernel/install-kernel.sh build/rootfs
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
- **Installer:** atikOS TUI and atikOS graphical installer (live ISO)
- **Hardware tracks:** three tiers — Reference Desktop (TBD), RT Reference (TBD), QEMU (deterministic CI)
- **Filesystem default:** btrfs с atikOS subvolume layout (`@`, `@home`, `@var-log`, `@var-cache`, `@atikos`, `@gen-<id>`)
- **Generation system:** safety rollback, не NixOS reproducibility; per-version co-installable kernels; `/home` никога не rollback-ва; `atikos.*` cmdline namespace reserved. Виж `docs/GENERATIONS.md`.
- **Rollout:** Phase A (layout + manifest) в M6/v0.1; Phase B (пълен rollback) в M10/v1.0; Phase C (transactional) — post-v1, opt-in
- **Config:** fragments = source of truth, snapshots = audit artifact
- **Regression signal:** cyclictest avg (max noisy in virt)
- **Kernel dependency injection:** absolute paths (make -C hazard)
- **Dev root login:** agetty exec bash (skip PAM) — installer will fix
- **QEMU boot:** direct kernel + rootfs.img with `snapshot=on` (root-owned img)
- **Tags:** `v0.<Y>.<Z>-m<N>` internal; `alpha-N`/`beta-N`/`1.0.0` public

## Historical M5 validation snapshot — 2026-10-15

- The latest ISO is about 258 MB. xorriso reports BIOS and UEFI El Torito
  entries and a hybrid system area.
- Direct-kernel QEMU boot with the ISO attached found `/dev/sr0`, mounted the
  SquashFS and overlay, switched root, and reached runit stage 2. This test
  bypasses Limine and does not verify the desktop session.
- QEMU's built-in Virtio GPU initialized, tty1 autologin worked, and Sway
  rendered after the atikOS user was added to `video`. Foot opened after its
  config was corrected. Waybar, `sv status`, and clean poweroff remain
  unverified.
- The full `mklive/build-iso.sh` orchestrator has not completed end-to-end in
  this environment; the latest ISO was rebuilt from the existing staged tree
  after the initramfs fixes.
- M5.4 USB/BIOS validation is skipped by user decision. No USB device was
  attached. OVMF loaded Limine; a temporary diagnostic ISO with serial logging
  reached runit stage 2 and showed the atikOS tty1 shell. The unmodified entry
  showed a black screen. In a diagnostic boot with the group and config fixes,
  Sway rendered and foot opened; Waybar was not visible.

### Follow-up notes from the October validation

The rebrand script now adds `atikos` to `video`, refreshes desktop defaults in an
existing home, and uses the corrected Sway and foot configs. Rebuild/rebrand the
rootfs and ISO, then confirm Waybar starts and repeat the visual check on that
artifact. USB boot remains skipped by user decision.

Sway now starts Waybar explicitly from its autostart config and captures its
output in `/home/atikos/.waybar.log`; the old `swaybar_command` delegation is
removed. This still needs a rebuilt ISO and QEMU visual validation.

The missing Waybar bar was traced to the configured PulseAudio module running
without a PulseAudio server, causing repeated file-descriptor exhaustion.
Desktop packages now include PulseAudio, ALSA PulseAudio compatibility, and
`pavucontrol`; rebrand enables D-Bus and adds atikOS to `audio`. The Sway session
will run inside `dbus-run-session`. Rebuild and validate this audio-enabled ISO.

The rootfs package lists now include `sudo`, `neovim`, and `glibc-locales` in
the main runtime; `vimb` is in the desktop set and has a Sway shortcut
(`Mod+Shift+B`). `fastfetch` remains the system-info command in place of
`neofetch`. Bootstrap configures and generates `en_US.UTF-8`; rebrand adds
`atikos` to `wheel` and grants NOPASSWD sudo for the ephemeral live profile.
Rebuild the rootfs/ISO and verify locale, commands, browser, and bar in the guest.

Desktop networking now uses NetworkManager with `network-manager-applet` in
the Waybar tray. Rebrand enables its runit service, disables `dhcpcd` to avoid
interface conflicts, and adds `atikos` to `network`. The minimal profile keeps
`dhcpcd`. Common Wi-Fi adapter firmware is in the runtime package set. The
applet is installed from the Void package repository; its current package is
based on GNOME upstream 1.36.0 rather than pinning the older 1.34.0 tarball.

Fastfetch now uses a custom colored ASCII `atikOS` logo from
`defaults/fastfetch/logo.txt` and a config that prints the atikOS name and
OS/system details in interactive terminals. The config and logo are installed for the live user and in
`/etc/skel`. Rebrand explicitly enables NetworkManager or the
minimal-profile `dhcpcd` service in runit's default directory for boot-time
network startup. Rebuild the rootfs/ISO to pick up these updates and confirm
internet access on the target hardware.
Sway uses a dark desktop wallpaper derived from `images/fastfetch-logo.png`,
installed under `/usr/share/backgrounds/atikos/` and assigned with `output * bg`
so it appears across workspaces and displays.
Sway sets Adwaita as its Xcursor theme at size 24, and the desktop package set
includes that theme. The login profile sets `WLR_NO_HARDWARE_CURSORS=1` to use
a software cursor for QEMU graphics compatibility. Rebrand installs the login
profile into the live `atikos` home as well as `/etc/skel`, so its cursor
environment applies to the actual autologin session.
The Waybar network module shows Wi-Fi/Ethernet state and opens `nmtui` on click.
Desktop rootfs builds use a persistent local XBPS repository and `xbps-src`
cache for the atikOS `nwg-drawer` package (upstream `v0.7.5`), rebuilding only
when its recipe changes; Go build tools are not installed in the finished
rootfs. Sway starts it resident in Sway launch mode, and
Waybar opens it from a left-side app-grid button. `Mod+d` remains assigned to
fuzzel. Rebuild the desktop rootfs/ISO and check the drawer in the guest.

## Дневна равносметка (2026-09-30)

Огромен ден:
- ✅ Doc-lock на Generation System (safety rollback, btrfs default, phased A/B/C)
- ✅ M3 code (Sway/Waybar stack, atikos user, tty1 launcher, virtio-input)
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

## atikOS engineering backlog

Only guidance that fits atikOS's Linux/Void desktop distribution scope is
included here. Embedded RTOS targets, a custom kernel, and the NexusRT `nrt`
SDK/CLI are outside this project's scope. These follow-up tasks do not change
M5 acceptance criteria or claim the work is implemented.

| When | Task | Concrete outcome |
|---|---|---|
| M3 follow-up / M5 desktop validation | Integrate `vimb` browser | Check Void package availability (or add a atikOS package template if needed), include it in the desktop package set, provide a usable default config/launcher, and verify it opens pages in the Sway session. |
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
ran. These augment atikOS work practices and do not replace the atikOS architecture
or roadmap in `CLAUDE.md`.

## Environment notes

- Dev host: `niki` on Debian 6.18.10+deb14 (trixie/sid), gcc 15.2.0
- Host toolchain installed: gcc make xz curl openssl bison flex libelf-dev dwarves qemu-system-x86 rt-tests docker busybox
- Sudo required for: `install-kernel.sh`, `mkimage.sh`, cleaning root-owned `build/rootfs/` after docker runs
- Docker: works as user (in `docker` group)
- Repo: `/home/niki/Projects/atikOS`, branch `main`
