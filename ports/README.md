# BGOS port

`port search NAME` searches the local catalog. Use `sudo port ignite on NAME`
to start a package through runit, `sudo port ignite on HOURS NAME` to set a
deadline in whole hours, and `sudo port ignite off NAME` to stop it. Package
commands run as the invoking user, or as the BGOS account when invoked directly
by root. JOE, Midnight Commander, ncmpcpp, and cmus start in detached
pseudoterminals. Invoke `joe`, `mc`, or `ncmpcpp` from your terminal for
interactive use. ncmpcpp needs a running MPD server configured in the client.
Use the port's `bin/cmus-remote` to control the supervised cmus instance.
aerc, NeoMutt, and meli also start in detached pseudoterminals. Run the client
from your terminal for interactive account setup. Claws Mail opens its
account setup in the desktop session.

Pass the current desktop session's environment through sudo when starting
Thunar, Zathura, MuPDF, imv, mpv, mako, or Claws Mail.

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
`~/.cache/bgos/nginx-VERSION` for the user who starts it.

## Building the packages

Use an unprivileged user in a BGOS development environment. Install the upstream
build dependencies using Void packages. Extract the upstream source releases,
then run the build commands from the BGOS checkout.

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
```

Use the release version in place of VERSION. Each build uses one build job
and a per-process virtual memory cap of 2 GiB, or 4 GiB for meli. The script
stages binaries and metadata in `build/ports`. The normal BGOS rootfs build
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
`52a347613224200d184b8272815bc5fa8cdd5878`.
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

The `/port/.ignited.json` state survives restart on an installed system.
Void's early boot hook removes expired activations before runit starts them.
