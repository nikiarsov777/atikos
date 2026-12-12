# atikOS port

## Commands

| Command | Root? | What it does |
| --- | --- | --- |
| `port search QUERY` | no | case-insensitive match against catalog `name`/`alias` |
| `port list` | no | catalog as a table with per-package activation status |
| `port status` | no | only ignited packages with remaining time and target user |
| `port info ALIAS` | no | catalog + runtime details for one package |
| `sudo port ignite on NAME` | yes | activate the package (permanent) |
| `sudo port ignite on HOURS NAME` | yes | start with an auto-off deadline in whole hours |
| `sudo port ignite off NAME` | yes | deactivate the package and stop its service, if present |

Catalog lives in `/var/lib/port/catalog.json`; the activation manifest lives
in `/var/lib/port/ignited.json`; the serialization lock is `/run/port.lock`.
Package trees stay under `/port/<name>/`, which contains only software.

Package commands run as the invoking user, or as the atikOS account when invoked
directly by root. JOE, Midnight Commander, ncmpcpp, cmus, and htop start in detached
pseudoterminals. Invoke `joe`, `mc`, or `ncmpcpp` from your terminal for
interactive use. ncmpcpp needs a running MPD server configured in the client.
Use the port's `bin/cmus-remote` to control the supervised cmus instance.
aerc, NeoMutt, and meli also start in detached pseudoterminals. Run the client
from your terminal for interactive account setup. Claws Mail opens its
account setup in the desktop session.

Run `htop` from your terminal for interactive use. Activate tmux with
`sudo port ignite on tmux`, then run `tmux` from your terminal to create or
attach to a session. Deactivation removes the command link. Use tmux itself
to close sessions.

Run `sudo port ignite on nmap` to make the `nmap` command available for
manual use. The port includes the command-line scanner and its data files.

Pass the current desktop session's environment through sudo when starting
Thunar, Zathura, MuPDF, imv, mpv, mako, Claws Mail, Viber, or Code - OSS.

```sh
sudo --preserve-env=DISPLAY,WAYLAND_DISPLAY,XDG_RUNTIME_DIR,DBUS_SESSION_BUS_ADDRESS,XAUTHORITY \
    port ignite on thunar
```

Replace `thunar` with the desired package alias. Zathura includes the Poppler
PDF plugin. MuPDF uses its OpenGL viewer through XWayland under Sway. imv
accepts image paths on the command line, and the supervised mpv window accepts
files by drag and drop. When the image includes the mako port, activate it with
`port ignite on mako` from the desktop session to enable notifications. Images
built without that port use the Void mako package and Sway autostart.
After reboot, if the saved session values are stale, run `port ignite off NAME`
and activate the package again from the current desktop session.

Viber Desktop is an optional proprietary x86-64 binary. To include it in
`build-local`, install `dpkg-deb` on the host and download the vendor package
into the sources directory before building.

```sh
curl -fL https://download.cdn.viber.com/cdn/desktop/Linux/viber.deb -o build/port-local/sources/viber-29.7.0.15.deb
```

The download URL tracks new releases. If the checksum fails, verify the
new release and update the version and checksum in `build-local` together.
Activate with `viber` in place of `thunar` above.

The `vscode` port builds Code - OSS from Microsoft's open-source editor
repository and uses the upstream Electron release. It ships the upstream
Code - OSS branding and extension configuration. Activate `vscode` from the
desktop session using the same sudo invocation above. Once active, `vscode`
also accepts the upstream command-line options and paths to open.

## LXC and QEMU

`sudo port ignite on lxc` and `sudo port ignite on qemu` put the commands on
PATH for manual use. Deactivation and timed expiry remove the command links.
Stop running containers and VMs from their own tools before deactivating the
package.

- Use `sudo lxc ls` to list containers and `sudo lxc start -n NAME` to start
  an existing container. Root-owned container data lives in `/var/lib/lxc`.
  The bundled default configuration gives containers a loopback interface.
- Use `qemu -accel tcg -m 2048 -cdrom /path/to/guest.iso` to boot an x86-64
  guest. QEMU includes GTK display support and user-mode networking.
  Run `/port/qemu-10.2.3/bin/qemu-img` to manage disk images.

## Local web servers

`sudo port ignite on nginx`, `sudo port ignite on lighttpd`, and
`sudo port ignite on h2o` start foreground services as the invoking user.
Their bundled configurations serve static files from `share/www` inside the
package and listen on loopback.

| Port package | Default address |
| --- | --- |
| nginx | `http://127.0.0.1:8080/` |
| lighttpd | `http://127.0.0.1:8081/` |
| h2o | `http://127.0.0.1:8082/` |

The configuration for each server is in its package under `etc`.
nginx keeps its PID file and temporary files under
`~/.cache/atikos/nginx-VERSION` for the user who starts it.

## Building the packages

Use an unprivileged user in a atikOS development environment. Install the upstream
build dependencies using Void packages. Extract the upstream source releases,
then run the build commands from the atikOS checkout.

```sh
./ports/build-package joe 4.8 /path/to/joe-4.8
./ports/build-package thunar VERSION /path/to/thunar-source
./ports/build-package mc VERSION /path/to/mc-source
./ports/build-package zathura VERSION /path/to/zathura-source /path/to/zathura-pdf-poppler-source
./ports/build-package mupdf VERSION /path/to/mupdf-source
./ports/build-package imv VERSION /path/to/imv-source
./ports/build-package ncmpcpp VERSION /path/to/ncmpcpp-source
./ports/build-package cmus VERSION /path/to/cmus-source
./ports/build-package mpv VERSION /path/to/mpv-source
./ports/build-package mako VERSION /path/to/mako-source
./ports/build-package aerc VERSION /path/to/aerc-source
./ports/build-package neomutt VERSION /path/to/neomutt-source
./ports/build-package meli VERSION /path/to/meli-source
./ports/build-package claws-mail VERSION /path/to/claws-mail-source
./ports/build-package nginx VERSION /path/to/nginx-source
./ports/build-package lighttpd VERSION /path/to/lighttpd-source
./ports/build-package h2o VERSION /path/to/h2o-source
./ports/build-package lxc VERSION /path/to/lxc-source
./ports/build-package qemu VERSION /path/to/qemu-source
./ports/build-package htop VERSION /path/to/htop-source
./ports/build-package tmux VERSION /path/to/tmux-source
./ports/build-package nmap VERSION /path/to/nmap-source
BUILD_SOURCEVERSION=COMMIT ./ports/build-package vscode VERSION /path/to/vscode-source
```

Use the release version in place of VERSION and the upstream Git commit in
place of COMMIT. The C and Rust builds use one build job, with four for QEMU.
They use a per-process virtual memory cap of 2 GiB, or 4 GiB for meli. The script
stages binaries and metadata in `build/ports`. The normal atikOS rootfs build
copies the staged packages into `/port`. The image also needs the shared libraries required by
the selected source releases.

On a Linux host with Bubblewrap and user namespaces, run
`./ports/build-local VOID-ROOT SOURCE-DIRECTORY`. Supply a user-owned x86-64
Void build root with the toolchain and development libraries. The source
directory holds the release archives for JOE 4.8, Thunar 4.20.10, Midnight
Commander 4.8.33, Zathura 2026.10.23, zathura-pdf-poppler 2026.07.18, MuPDF
1.28.0, imv 5.0.1, ncmpcpp 0.10.1, cmus 2.12.0, mpv 0.42.0, mako 1.11.0,
aerc 0.22.1, NeoMutt 20260616, meli 0.8.13, Claws Mail 4.4.0,
nginx 1.30.9, lighttpd 1.4.85, and H2O 2.3.0-dev at upstream commit
`52a347613224200d184b8272815bc5fa8cdd5878`, plus VS Code 1.150.0, LXC 6.0.6
and QEMU 10.2.3, htop 3.5.3, tmux 3.8, and Nmap 7.993.
The archive names and checksums are in `build-local`. Install
the Zathura and zathura-pdf-poppler build dependencies from Void, with
SyncTeX optional, and the MuPDF development libraries for OpenGL, X11,
OpenSSL, and libjpeg-turbo. The media ports use the Void development libraries
for their selected features, including FFmpeg 6, ALSA and PulseAudio for
cmus and mpv, and the Wayland protocols and basu for mako. The host needs
`xz` with lzip support. The script verifies the archive hashes, builds
sequentially inside the local root, and checks the dynamic libraries.

aerc uses Go 1.26 or newer, scdoc and libnotmuch development headers. meli
uses Rust 1.85 or newer, Cargo and development headers for OpenSSL, SQLite,
libcurl, D-Bus and GPGME. Populate the Go and Cargo caches using their upstream
manifests before building offline. For `build-local`, fetch from the
extracted source directories using the Void toolchain and point
`GOMODCACHE` to `build/port-local/work/go/pkg/mod` and `CARGO_HOME` to
`build/port-local/work/.cargo` using absolute paths. Run `go mod download`
for aerc and `cargo fetch --locked` for meli. NeoMutt uses ncurses, OpenSSL,
GPGME, libnotmuch, SASL, SQLite and the DocBook toolchain. Claws Mail uses GTK
3, GnuTLS and libetpan.

The web server builds use the OpenSSL and zlib development libraries.
nginx and lighttpd also use PCRE2. H2O uses CMake and Ninja.

LXC uses Meson and the Void development packages for libcap, libseccomp,
AppArmor, SELinux, OpenSSL and D-Bus. QEMU uses Meson, Ninja, Python
packaging, and the Void development packages for GLib, GTK 3, Pixman and
libslirp. Use the QEMU release archive with its bundled source subprojects.
htop and tmux use the ncurses development libraries. tmux also uses libevent
and Bison.
Nmap uses the OpenSSL development package and the libraries bundled in its
source archive.

Code - OSS uses Node.js 24.22.3 and pnpm 12.16.0. Provide them on the build
shell's PATH, or place the toolchain under `build/port-local/work/vscode-node`
for `build-local`. Install the Void development packages for X11, libxkbfile,
libsecret, libxml2, and Kerberos, plus Git, Python, gzip, unzip, and a C/C++ toolchain.
The build needs HTTPS access for the locked pnpm dependencies, upstream
extensions, and Electron downloads. The Node build uses a 4 GiB V8 heap cap
and needs several GiB of temporary disk space.

The `/var/lib/port/ignited.json` state survives restart on an installed
system. The boot-time sweep (`/usr/bin/port _boot` from `/etc/rc.local`)
removes expired activations before runit starts them. Legacy installs with
`/port/.ignited.json` are migrated on the next sweep.

## Tab completion

Package names complete at the NAME position of `port ignite on [HOURS] <TAB>`
and `port ignite off <TAB>`. Bash users need `bash-completion` installed (it
ships in the atikOS base package set); zsh users get it through
`/usr/share/zsh/site-functions/_port` once `compinit` runs.

```
$ sudo port ignite on jo<TAB>
joe
$ sudo port ignite off <TAB><TAB>
joe   mc   vscode
```

## Troubleshooting

- `sv status portd` — status of the reaper supervisor.
- `/var/log/socklog/portd/current` — reaper log when socklog is enabled.
- "Existing system entry: /usr/bin/NAME" — another package already owns the
  binary name. Rename the port or extinguish the conflicting one first.
- Stale state after an unclean shutdown clears on the next `port _boot` or
  within 5 seconds once `portd` is up.

## Bootstrapping the Void build root

`build-local` needs a user-owned Void root with the toolchain and development
libraries. Create one with:

```sh
sudo ./ports/bootstrap-void-root.sh /path/to/void-root \
    /home/niki/Projects/atikOS/build/port-local/sources
```

The script installs `base-minimal` plus the build dependencies listed below,
unpacks the bundled Node 24.22.3 toolchain into `build/port-local/work/vscode-node`,
installs pnpm 12.16.0 there, and chowns the root to the invoking user.
