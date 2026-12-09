# BGOS port

`port search NAME` searches the local catalog. Use `sudo port ignite on NAME`
to start a package through runit, `sudo port ignite on HOURS NAME` to set a
deadline in whole hours, and `sudo port ignite off NAME` to stop it. Package
commands run as the invoking user, or as the BGOS account when invoked directly
by root. JOE and Midnight Commander start in detached pseudoterminals. Invoke
`joe` or `mc` from your terminal for interactive use.

To start Thunar in the current desktop session, pass its session environment
through sudo:

```sh
sudo --preserve-env=DISPLAY,WAYLAND_DISPLAY,XDG_RUNTIME_DIR,DBUS_SESSION_BUS_ADDRESS,XAUTHORITY \
    port ignite on thunar
```

Thunar needs an active graphical session. After reboot, launch it with the
current session environment after running `port ignite off thunar` if the
previous session values are stale.

## Building the initial packages

Use an unprivileged user in a BGOS development environment. Install the upstream
build dependencies using Void packages. Extract the upstream source releases,
then run from the BGOS checkout:

```sh
./ports/build-package joe 4.8 /path/to/joe-4.8
./ports/build-package thunar VERSION /path/to/thunar-source
./ports/build-package mc VERSION /path/to/mc-source
```

Use the release version in place of VERSION. Each build uses one make or Meson
job and a 2 GiB virtual memory limit per process. The script stages binaries
and metadata in `build/ports`. The normal BGOS rootfs build copies the staged
packages into `/port`. The image also needs the shared libraries required by
the selected source releases.

On a Linux host with Bubblewrap and user namespaces, run
`./ports/build-local VOID-ROOT SOURCE-DIRECTORY`. Supply a user-owned x86-64
Void build root with the toolchain and development libraries. The source
directory holds the release archives for JOE 4.8, Thunar 4.20.10, and Midnight
Commander 4.8.33. The script verifies their hashes, builds them sequentially
inside the local root, and checks their dynamic libraries.

The `/port/.ignited.json` state survives restart on an installed system.
Void's early boot hook removes expired activations before runit starts them.
