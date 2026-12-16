# atikOS

Real-time минимална Linux дистрибуция за системни администратори и разработчици.
A minimal real-time Linux distribution for system administrators and developers.

---

## Български

**atikOS** е real-time Linux дистрибуция, фокусирана върху ниско закъснение, минимализъм и пълен контрол върху системата.

### Технически стек

- **Ядро:** Linux + PREEMPT_RT patch
- **База:** Void Linux (glibc) fork
- **Init:** runit
- **Работна среда:** Sway (Wayland) + Waybar + foot + fuzzel + mako
- **Браузър:** vimb
- **Bootloader:** Limine (BIOS + UEFI)
- **Филесистема:** btrfs със subvolume layout за rollback
- **Пакетен мениджър:** XBPS (форк на Void repo)
- **Архитектура:** x86_64
- **Лиценз:** MIT (собствен код) / GPLv2 (ядро и наследени компоненти)

### Port — временно активиране на програми

`port` е активаторът на пакети в atikOS. Основните програми (Sway, Waybar, foot, vimb, fuzzel) идват с ОС-а и не могат да бъдат гасени. Опционалните стоят предварително компилирани в `/port` и се връзват към `/usr/bin` само когато ги запалиш.

```sh
port search <name>              # търсене в локалния /port индекс
port ignite on <name>           # запалва безсрочно
port ignite on <n> <name>       # запалва за n часа
port ignite off <name>          # гаси
port list                       # активни запалвания
```

Запалванията с таймер се записват в `ignited` state файла и се гасят автоматично при изтичане — дори след рестарт.

### Статус

Pre-alpha. В активна разработка. Milestone план в [`CLAUDE.md`](./CLAUDE.md).

### Компилация

```sh
./build.sh      # създава build/atikos-live.iso
./qemu.sh       # стартира ISO в QEMU
./run.sh        # build + boot с една команда
```

Нужни са зависимости за компилация, QEMU и OVMF (UEFI firmware).

### Инсталация

TUI инсталатор (`atikos-install`) и Calamares GUI — в разработка (M6/M7).

### Документация

- [`PORT.md`](./PORT.md) — спецификация на `port`
- [`docs/`](./docs) — технически бележки
- [`site/`](./site) — landing сайт

---

## English

**atikOS** is a real-time Linux distribution focused on low latency, minimalism and full system control.

### Stack

- **Kernel:** Linux + PREEMPT_RT patch
- **Base:** Void Linux (glibc) fork
- **Init:** runit
- **Desktop:** Sway (Wayland) + Waybar + foot + fuzzel + mako
- **Browser:** vimb
- **Bootloader:** Limine (BIOS + UEFI)
- **Filesystem:** btrfs with subvolume layout for rollback
- **Package manager:** XBPS (forked from Void)
- **Architecture:** x86_64
- **License:** MIT (own code) / GPLv2 (kernel and inherited components)

### Port — timed program activation

`port` is the atikOS package activator. Core programs (Sway, Waybar, foot, vimb, fuzzel) ship with the OS and cannot be turned off. Optional programs live precompiled in `/port` and are only linked into `/usr/bin` when you ignite them.

```sh
port search <name>              # search the local /port index
port ignite on <name>           # ignite indefinitely
port ignite on <n> <name>       # ignite for n hours
port ignite off <name>          # extinguish
port list                       # list active ignitions
```

Timed ignitions are recorded in the `ignited` state file and auto-extinguished on expiry — even across reboots.

### Status

Pre-alpha. Under active development. Milestone plan in [`CLAUDE.md`](./CLAUDE.md).

### Build

```sh
./build.sh      # produces build/atikos-live.iso
./qemu.sh       # boots the ISO in QEMU
./run.sh        # build + boot in one step
```

Requires build dependencies, QEMU and OVMF (UEFI firmware).

### Install

TUI installer (`atikos-install`) and a Calamares GUI wrapper are in development (M6/M7).

### Documentation

- [`PORT.md`](./PORT.md) — `port` specification
- [`docs/`](./docs) — technical notes
- [`site/`](./site) — landing page

---

*atikOS · MIT / GPLv2*
