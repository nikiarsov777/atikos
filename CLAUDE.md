# atikOS — atikOS

Real-time минимална Linux дистрибуция за sysadmin & developers.

**License:** MIT (собствен код) + GPLv2 (kernel и наследени компоненти)
**Architecture:** x86_64
**RT target:** Low jitter (soft-RT, < 1ms; hard-RT < 100µs като stretch goal)

---

## Фиксиран стек

| Компонент | Избор |
|---|---|
| База | Void Linux (glibc) fork |
| Kernel | Linux + PREEMPT_RT patch |
| Init | runit |
| Package manager | XBPS (Void repo → форк в M4) |
| Compositor | Sway (wlroots) |
| Status bar | Waybar |
| Terminal | foot |
| Browser | vimb |
| Launcher | fuzzel |
| Notifications | mako |
| Sysinfo | Fastfetch |
| Seat mgmt | seatd |
| Bootloader | Limine (BIOS + UEFI) |
| Elevation | sudo |
| Installer (TUI) | собствен `atikos-install` |
| Installer (GUI) | Calamares (само в live ISO) |
| ISO builder | форк на `void-mklive` |
| Filesystem (default) | btrfs (subvolume layout за rollback) |
| Rollback / generations | atikOS Generation System (виж `docs/GENERATIONS.md`) |

---

## Структура на repo

```
atikOS/
├── CLAUDE.md              # този файл (план и context за агентите)
├── README.md
├── LICENSE                # MIT
├── kernel/                # RT kernel: fragments, profiles, snapshots, build
│   ├── build.sh                 # profile-driven build
│   ├── qemu-test.sh             # interactive QEMU boot
│   ├── qemu-bench.sh            # cyclictest regression
│   ├── regenerate-snapshots.sh
│   ├── verify-snapshots.sh
│   ├── config/
│   │   ├── fragments/           # source of truth (Kconfig snippets)
│   │   │   ├── base.config
│   │   │   ├── x86_64.config
│   │   │   ├── uefi.config
│   │   │   ├── rt.config
│   │   │   ├── storage.config
│   │   │   ├── net.config
│   │   │   ├── drm.config
│   │   │   ├── security.config
│   │   │   └── profiles/
│   │   │       ├── generic.config   # acceptance profile
│   │   │       └── qemu.config      # dev/CI fast loop
│   │   └── snapshots/               # generated audit trail
│   │       └── <kver>-<rtver>/
│   ├── qemu/
│   │   ├── baseline.json            # dev-qemu baseline (non-reference)
│   │   └── cyclictest-reference.txt
│   └── patches/
├── packages/              # XBPS templates (форк на void-packages подмножество)
│   └── srcpkgs/
├── mklive/                # ISO builder (форк на void-mklive)
├── installer/
│   ├── atikos-install/      # TUI installer (POSIX shell + dialog/whiptail)
│   └── calamares/         # Calamares конфиг и модули
├── artwork/               # boot splash, wallpapers, лого
├── defaults/              # /etc skeletons
│   ├── sway/
│   ├── waybar/
│   ├── foot/
│   ├── runit/
│   └── skel/
├── scripts/
│   └── atikos-rt-tune       # runtime RT tuning
└── docs/
```

---

## Фази и milestones

| M | Deliverable | Est. |
|---|---|---|
| M1 | RT kernel builds + boots в QEMU | ✅ v0.0.1-m1 |
| M2 | Минимален rootfs, runit init, tty login | ✅ v0.0.2-m2 |
| M3 | Sway + Waybar сесия + vimb browser integration | 1 wk |
| M4 | XBPS форк + първи локален repo build | 2 wk |
| M5 | Live ISO boot-ва в QEMU и на metal | 2 wk |
| M6 | TUI installer (atikos-install) + Generation Phase A (btrfs layout, manifests) | 2 wk |
| M7 | Calamares интеграция | 1 wk |
| M8 | RT tuning + cyclictest бенчмарки < 1ms | 1 wk |
| M9 | **Alpha release** (ships Generation Phase A) | — |
| M10 | Generation Phase B: `atikos-generation` CLI, rollback от bootloader, watchdog | 2 wk |

---

## Фаза 1 — RT Kernel

- База: Linux stable (6.12 LTS към момента) + `PREEMPT_RT` patch от `kernel.org/pub/linux/kernel/projects/rt/`
- Основни `CONFIG_*`:
  - `CONFIG_PREEMPT_RT=y`
  - `CONFIG_HIGH_RES_TIMERS=y`
  - `CONFIG_NO_HZ_FULL=y`
  - `CONFIG_HZ_1000=y`
  - `CONFIG_CPU_FREQ_DEFAULT_GOV_PERFORMANCE=y`
  - Изключено: FTRACE (освен минимум), KASAN, debug info в prod build
  - Изключено: ISDN, legacy WiFi (prism54, etc.), JFS, ReiserFS, стари SCSI
  - Оставено: ext4, btrfs, xfs (opt), vfat, exfat; ALSA core; Intel/AMD/Nouveau DRM
- Метод: `make defconfig` → `make localmodconfig` върху референтен хардуер → ръчна ревизия
- Цел: kernel image < 8 MB, initramfs < 20 MB

## Фаза 2 — Базова система

Минимален runtime package set:
- **Core:** glibc, coreutils, util-linux, busybox (initramfs)
- **Init:** runit + собствени service дефиниции
- **Net:** iproute2, dhcpcd, wpa_supplicant (default), iwd (опция), wireless-regdb, iw, rfkill
- **Audio:** PipeWire + wireplumber с RT конфигурация, alsa-utils, alsa-ucm-conf, sof-firmware
- **Media:** v4l-utils (UVC webcam поддръжка — виж `docs/HARDWARE.md`)
- **Firmware:** linux-firmware (non-free, задължително в live ISO, opt-in checklist при install)
- **Graphics:** mesa (minimal), libdrm, seatd
- **Wayland:** wayland, wlroots, sway, swaybg, swayidle, swaylock, xdg-desktop-portal-wlr
- **UX:** waybar, foot, fuzzel, mako, fastfetch
- **Fonts:** JetBrains Mono + Nerd Font symbols

## Фаза 3 — Latency tuning по подразбиране

- `/etc/security/limits.d/rt.conf`:
  ```
  @rtusers  -  rtprio     99
  @rtusers  -  memlock    unlimited
  @rtusers  -  nice       -20
  ```
- Kernel cmdline (генериран от installer според CPU):
  `preempt=full threadirqs mitigations=off nowatchdog nmi_watchdog=0 isolcpus=<N> nohz_full=<N> rcu_nocbs=<N>`
- Disabled by default: bluetooth, cups, avahi (opt-in при install)
- `atikos-rt-tune` — shell скрипт:
  - IRQ affinity към housekeeping cores
  - CPU governor → `performance`
  - Transparent Huge Pages → `never`
  - `vm.swappiness=1`, `vm.stat_interval=120`
  - Disable NMI watchdog runtime
- `cyclictest` предустановен

## Фаза 4 — Build система

- Форк на `void-packages` подмножество (само нужните пакети + atikOS-specific)
- Форк на `void-mklive` за ISO генериране
- CI: GitHub Actions — build ISO при tag, публикуване като release asset
- Repo host: собствен S3/CDN за XBPS repo

## Фаза 5 — Installer

**atikos-install (TUI, POSIX sh + whiptail):**
1. Locale/keymap
2. Hostname / user / sudo group
3. **Network:** автоматично скипва при активен ethernet; при наличие на WiFi адаптер — scan → SSID picker → WPA PSK → wpa_supplicant+dhcpcd в live env
4. **Firmware (non-free):** checklist от открити vendor families (Intel WiFi, ath, Realtek, MediaTek, Broadcom, amdgpu, i915, SOF audio); default = pre-checked ако модулът е зареден в live env; скриптът премахва неселектираните blobs от `/usr/lib/firmware` в target
5. Disk partitioning (guided ext4/btrfs, manual)
6. Optional LUKS + LVM
7. **RT profile:**
   - `desktop` — soft-RT, всички cores available, threadirqs
   - `workstation` — 1 isolated core за RT workloads
   - `hard-rt` — CPU isolation, nohz_full, aggressive tuning
   - `server` — no GUI, headless
6. Bootloader (Limine) install
7. Post-install hooks (enable runit services)

**Calamares:** GUI wrapper върху същата логика; налично само в live ISO.

## Фаза 6 — Live ISO

- Bootloader: **Limine** (BIOS + UEFI single config)
- Squashfs + zstd
- Autologin в live user → Sway auto-start
- Welcome overlay с бутон „Install atikOS" (стартира Calamares)
- Fastfetch при първи TTY login

---

## Отворени неща / бъдещи решения

- Secure Boot support (shim + подписан kernel) — post-alpha
- ARM64 порт — не в scope за v1
- Собствен репо hosting и mirror стратегия
- Nerd Font пакетиране (лицензни съображения)
- Собствен brand identity (лого, боя, wallpapers) — artwork/ TBD

## Работни правила

- Всеки собствен код: MIT header
- Kernel patches: GPLv2 (наследено)
- Shell скриптове: POSIX sh където е възможно, bash само при нужда
- Commit style: Conventional Commits (`feat:`, `fix:`, `chore:`)
- Никакви бинарни blob-ове в repo — само от upstream или package build

---

*Този документ е source of truth за плана. Обновявай при промени в архитектурните решения.*
