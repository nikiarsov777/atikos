# atikOS runit services

Service дефиниции за runit. Всяка папка съдържа `run` скрипт (задължителен),
опционално `finish` и `log/run`.

## Планирани services (M2)

- `agetty-tty1..6` — TTY login
- `dhcpcd` — network for minimal/headless images
- `NetworkManager` — network management for desktop images; disables `dhcpcd`
- `seatd` — seat management за Wayland (не-root Sway)
- `dbus` — session bus
- `udevd` — device management
- `wpa_supplicant` — Wi-Fi (opt-in)

## Disabled by default (opt-in)

- `bluetoothd`
- `cupsd`
- `avahi-daemon`

## Enable / disable

```
ln -s /etc/sv/<service> /var/service/    # enable
rm /var/service/<service>                # disable
sv status <service>                      # check
```

Service дефиниции идват с M2.
