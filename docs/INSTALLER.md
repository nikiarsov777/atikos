# atikOS operating system installer

## Installation model

`atikos-install` installs a persistent atikOS system from the running Live ISO to
a selected internal, USB, or virtual disk. It copies the ISO's SquashFS rootfs offline;
the installed system therefore has the same desktop package set as the ISO.
Additional package selection is not offered in this offline flow.

The installer offers two target modes:

- **Whole disk:** creates a GPT disk with a BIOS boot partition, a 512 MiB EFI
  System Partition, and a Btrfs root partition. The entire disk is erased.
  The installer clears the new BIOS boot partition so leftover filesystem
  signatures cannot prevent Limine from installing its boot code.
- **Existing partitions:** choose an existing FAT32 EFI
  System Partition of at least 100 MiB and a root partition of at least 8 GiB
  on the same disk. The installer checks that the EFI partition has enough
  free space for the kernel and initramfs before formatting root.
  Only the selected root partition is formatted as Btrfs. The EFI partition is
  preserved and receives atikOS files under `EFI/atikOS`.
  - A UEFI live session registers atikOS with efibootmgr.
  - A legacy live session automatically uses BIOS/GPT and leaves
    `EFI/BOOT` untouched. BIOS requires a single
    unformatted BIOS Boot partition of at least 1 MiB on the same disk.
    Limine replaces the MBR boot code and BIOS Boot partition contents
    and stores its files in `/limine` on the EFI partition.

For a dual-boot setup, the graphical installer can open **GNOME Disks** from
the target-mode screen. Create or resize partitions there, close the editor,
and select the resulting EFI and atikOS partitions. GNOME Disks applies its own
operations before the atikOS installation confirmation. Available resize
operations depend on the filesystem and the tools installed in Live.

Both target modes offer optional **LUKS2** encryption for the Btrfs system
partition. Limine loads the kernel and initramfs from the unencrypted EFI
partition. The initramfs asks for the disk passphrase using a US keyboard
layout before mounting Btrfs.

Btrfs subvolumes follow `docs/GENERATIONS.md`. The installer sets locale,
keyboard layout, time zone, hostname, username, and password; the installed
user has password-protected sudo and a normal login prompt. The Live-only
Waybar installer button and Sway shortcut are removed from the installed
user's configuration and `/etc/skel`.

The whole-disk mode erases the selected disk. The installer shows device and
partition details and asks for explicit confirmation before formatting. It
requires typing the exact device path. Existing-partition mode lists eligible
EFI and root partitions, including mounted ones (which it unmounts only after
the final confirmation), and asks the user to confirm the root partition path.

Before it offers a target disk, it checks that the Live ISO contains the
SquashFS, kernel, initramfs, and both Limine boot files. Installation errors
are recorded in the root-only Live session log. Use
`sudo tail -n 40 /run/atikos-install.log` before restarting the installer
or rebooting. The next run replaces the log. Unexpected failures also
display the current install stage.

The Waybar button and `Mod+Shift+I` open the graphical installer.
Run `sudo /usr/local/sbin/atikos-install` for the terminal interface.
Both interfaces use the same disk checks, confirmation screens and
installation code. The graphical dialogs run as the Live user. Only the
installation process runs as root.

## QEMU workflow

Build the ISO, then start QEMU:

```sh
./build.sh
./qemu.sh
```

QEMU creates and keeps a 16 GiB virtual USB target at
`build/qemu-install-target.qcow2`. Run `sudo /usr/local/sbin/atikos-install`
inside the guest. The target image persists between QEMU runs. In this default
setup the guest's `/dev/sda` is this virtual image; installing there does not
write to a physical USB drive attached to the host.

Use this Live ISO workflow to exercise the installer. `run2.sh` boots the
installed `rootfs.img` directly for desktop development; it does not mount a
Live ISO at `/live/source`, so the installer correctly refuses to proceed.

To boot the installation afterward:

```sh
ATIKOS_BOOT_TARGET=1 ./qemu.sh
```

For a UEFI boot check, pass an OVMF firmware image:

```sh
ATIKOS_BOOT_TARGET=1 ATIKOS_QEMU_OVMF=/usr/share/OVMF/OVMF_CODE.fd ./qemu.sh
```

To use a physical USB device instead of the virtual target, unmount it on the
host, give QEMU read/write access to its whole-device path, and run:

```sh
ATIKOS_INSTALL_TARGET=/dev/disk/by-id/usb-YOUR_DEVICE ./qemu.sh
```

QEMU prints whether it attached a virtual image or a physical block device and
checks read/write access before launch. The installer sees the passed-through
USB device as a disk. Its contents are erased only after the in-guest
confirmation steps. Do not use a partition path.

## Boot path

The ISO initramfs supports both `root=live:LABEL=ATIKOS_LIVE` (Live SquashFS
overlay) and `root=UUID=... rootfstype=btrfs rootflags=subvol=@` (installed
system). The installed system boots the kernel and initramfs from its EFI
partition and mounts its Btrfs root by UUID.

## Current limitations

- Offline installation preserves the desktop package composition of the ISO;
  profiles and extra packages are not selectable in this version.
- The installer targets x86_64 with UEFI and legacy BIOS boot support.
- Secure Boot, encryption, arbitrary partition layouts, and online package
  installation are not part of this install path.

## Reference

- [Whiptail Bash Shell Scripting reference](https://en.wikibooks.org/wiki/Bash_Shell_Scripting/Whiptail)
- [Limine installation usage](https://github.com/limine-bootloader/limine/blob/v12.x/USAGE.md)
