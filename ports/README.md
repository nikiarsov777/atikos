# BGOS port

`port search NAME` searches the local catalog. Use `sudo port ignite on NAME`
to start a package through runit, `sudo port ignite on HOURS NAME` to set a
deadline in whole hours, and `sudo port ignite off NAME` to stop it. Package
commands run as the invoking user, or as the BGOS account when invoked directly
by root. JOE and Midnight Commander start in detached pseudoterminals. Invoke
`joe` or `mc` from your terminal for interactive use.

To start Thunar, Zathura, or MuPDF in the current desktop session, pass its
session environment through sudo:

```sh
sudo --preserve-env=DISPLAY,WAYLAND_DISPLAY,XDG_RUNTIME_DIR,DBUS_SESSION_BUS_ADDRESS,XAUTHORITY \
    port ignite on thunar
```

Replace `thunar` with `zathura` or `mupdf` as needed. Zathura includes the
Poppler PDF plugin. MuPDF uses its OpenGL viewer through XWayland under Sway.
After reboot, if the saved session values are stale, run `port ignite off NAME`
and activate the viewer again from the current desktop session.

## Building the packages

Use an unprivileged user in a BGOS development environment. Install the upstream
build dependencies using Void packages. Extract the upstream source releases,
then run from the BGOS checkout:

```sh
./ports/build-package joe 4.8 /path/to/joe-4.8
./ports/build-package thunar VERSION /path/to/thunar-source
./ports/build-package mc VERSION /path/to/mc-source
./ports/build-package zathura VERSION /path/to/zathura-source /path/to/zathura-pdf-poppler-source
./ports/build-package mupdf VERSION /path/to/mupdf-source
```

Use the release version in place of VERSION. Each build uses one make or Meson
job and a 2 GiB virtual memory limit per process. The script stages binaries
and metadata in `build/ports`. The normal BGOS rootfs build copies the staged
packages into `/port`. The image also needs the shared libraries required by
the selected source releases.

On a Linux host with Bubblewrap and user namespaces, run
`./ports/build-local VOID-ROOT SOURCE-DIRECTORY`. Supply a user-owned x86-64
Void build root with the toolchain and development libraries. The source
directory holds the release archives for JOE 4.8, Thunar 4.20.10, Midnight
Commander 4.8.33, Zathura 2026.10.23, zathura-pdf-poppler 2026.07.18, and
MuPDF 1.28.0. The archive names and checksums are in `build-local`. Install
the Zathura and zathura-pdf-poppler build dependencies from Void, with
SyncTeX optional, and the MuPDF development libraries for OpenGL, X11,
OpenSSL, and libjpeg-turbo. The host needs `xz` with lzip support. The
script verifies the archive hashes, builds sequentially inside the local
root, and checks the dynamic libraries.

The `/port/.ignited.json` state survives restart on an installed system.
Void's early boot hook removes expired activations before runit starts them.
