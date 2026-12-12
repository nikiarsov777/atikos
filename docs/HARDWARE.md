# atikOS — Hardware Support

Разширен scope spec за WiFi, аудио и webcam, освен ethernet / блок-устройства / GPU.
Fallback политика: когато kernel модулът го има, но firmware липсва — устройството се показва като "disabled by firmware" в `dmesg`; потребителят може да го включи чрез `xbps-install linux-firmware` post-install.

---

## Kernel fragments

| Fragment | Съдържание |
|---|---|
| `kernel/config/fragments/net.config` | ethernet core + USB NICs + virtio-net |
| `kernel/config/fragments/wireless.config` | 802.11 драйвери (вж. матрицата по-долу) |
| `kernel/config/fragments/audio.config` | ALSA core, HDA, USB audio, Intel SOF, AMD ACP |
| `kernel/config/fragments/media.config` | V4L2 core + UVC webcam |

Всички са включени в `profiles/generic.config`; `profiles/qemu.config` ги пропуска за по-бърз CI.

---

## WiFi — поддържани чипсети

| Семейство | Драйвери | Firmware package |
|---|---|---|
| Intel | iwlwifi + iwlmvm/iwldvm | `linux-firmware` (iwlwifi-\*) |
| Qualcomm Atheros | ath9k, ath10k_pci/sdio/usb, ath11k_pci/ahb, ath12k | `linux-firmware` (ath10k/11k/12k) |
| Realtek | rtw88 (8822B/C, 8723D, 8821C), rtw89 (8852A/B/C, 8922A), rtl8xxxu, rtlwifi | `linux-firmware` (rtw88, rtw89, rtlwifi) |
| MediaTek | mt76 family — mt7601u, mt76x0/x2, mt7601/3/15/21/25/63/96 | `linux-firmware` (mediatek/) |
| Broadcom | brcmfmac (PCIe+SDIO+USB), brcmsmac | `linux-firmware` (brcm/) |
| Marvell | mwifiex (PCIe/SDIO/USB) | `linux-firmware` (mrvl/) |
| Ralink legacy | rt2800pci/usb | `linux-firmware` |

**Default WiFi stack:** `wpa_supplicant` + `dhcpcd`. `iwd` е opt-in (mutually exclusive).
**Regulatory DB:** `wireless-regdb` (userspace).

Не се поддържа: prism54, libertas, HostAP, TI WiLink (wl12xx/18xx), WEP connect в installer.

---

## Audio — поддържани устройства

| Клас | Детайли |
|---|---|
| HD-Audio Intel/AMD | `snd_hda_intel` + кодеци realtek, hdmi, conexant, cirrus, cs8409, analog, cmedia, sigmatel, via, ca0110/0132 |
| USB audio (headsets, DAC, webcam микрофони) | `snd_usb_audio` |
| Intel SOF (Tiger Lake+, ThinkPad T14/X1 нови, Dell XPS modern) | `snd_soc_sof_intel_*` + `sof-firmware` пакет |
| AMD ACP (Rembrandt / Phoenix) | `snd_soc_amd_*` |

**Userspace:** PipeWire + wireplumber с RT конфиг (realtime priority = 88, default via `/etc/security/limits.d/rt.conf`). ALSA UCM configs от `alsa-ucm-conf`.

Не се поддържа: ISA звукови карти, OSS emulation.

---

## Webcam

**Scope: само UVC (USB Video Class).**

- Driver: `uvcvideo` (`CONFIG_USB_VIDEO_CLASS=m`)
- Userspace: `v4l-utils` (`v4l2-ctl --list-devices`)
- Покрива 95%+ от USB webcam-и продавани от ~2008 г. нататък (Logitech C270/920/StreamCam, повечето лаптопни вътрешни USB webcam-и преди IPU)

**Post-alpha scope (НЕ включено сега):**
- Intel IPU6 (ThinkPad X1 Carbon Gen 10+, Dell XPS 13 Plus, нови лаптопи с MIPI CSI камери) — изисква libcamera + ipu6-camera-bins (non-free, сложен userspace stack)
- Аналогов TV / DVB tuners — изключени умишлено
- Webcam-и с частни GSPCA bridges — възможно post-alpha при търсене

---

## Firmware strategy

**Политика:** non-free firmware е `opt-in` при install, задължителен в live ISO.

1. **Live ISO** включва пълен `linux-firmware` + `sof-firmware` + `wireless-regdb`, за да работи out-of-the-box WiFi/audio/webcam при live boot (нужно за `step_network` в installer).
2. **Installer** (`step_firmware`) предлага всички Wi-Fi семейства от списъка по-долу с отметка по подразбиране. Така мрежовият firmware се запазва дори когато `lsmod` пропусне драйвера. За графика, звук и камера списъкът зависи от заредените модули. Отказът от диалога премахва firmware.
3. **Vendor families** (виж `detect_firmware_families` в installer): `intel-wifi`, `ath`, `realtek-wifi`, `mediatek-wifi`, `broadcom-wifi`, `amdgpu`, `i915`, `sof`.
4. **Post-install** При липсващ Wi-Fi firmware и налична кабелна връзка изпълни `sudo xbps-install -Sf linux-firmware-network` и рестартирай. Принудителната преинсталация възстановява изтритите файлове, дори когато пакетът вече е регистриран като инсталиран.

**License disclaimer:** всички файлове под `linux-firmware` са binary blobs под WHENCE-указаните vendor лицензи — не MIT, не GPLv2. В atikOS repo-то не живее нито един blob; само template-ът на XBPS пакета.

---

## Installer flow (нова схема)

```
1. Locale / keymap
2. Timezone
3. Hostname / user / password
4. Network (step_network)          ← НОВО
     - skip ако default route вече съществува
     - иначе: скан → SSID picker → WPA PSK → associate → DHCP
5. Firmware (step_firmware)        ← НОВО
     - detect → whiptail checklist → list in FIRMWARE_FAMILIES
6. Target (whole-disk / existing partitions / cfdisk)
7. Encryption (LUKS2 opt)
8. Summary / confirm
9. install_system()
     - partition → mkfs → copy squashfs
     - apply_firmware_selection() ← премахва неизбраните blobs
     - locale / keyboard / user / bootloader / generation manifest
```

---

## Testing matrix (цели за M5/M6)

| Hardware clas | Test | Status |
|---|---|---|
| QEMU virtio-net | ethernet DHCP → net online, skip WiFi step | TODO |
| USB WiFi stick (RTL8811AU) | scan → associate → DHCP в installer | TODO |
| Intel AX200/AX210 PCIe | scan → associate → DHCP | TODO |
| Logitech C270 UVC webcam | `v4l2-ctl --list-devices` показва `/dev/video0` | TODO |
| Intel HDA realtek laptop audio | `aplay -l` показва HDA card | TODO |
| Intel SOF laptop (TGL+) | PipeWire намира SOF carrd | TODO |
| Firmware opt-out | install без non-free → WiFi не зарежда, но ethernet работи | TODO |
