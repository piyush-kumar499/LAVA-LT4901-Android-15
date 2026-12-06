# 01 — Requirements

## Supported device

- **LAVA LT4901** only.
- Chipset: MediaTek MT8786, Android 15 vendor base (vendor API 202404).
- Check before doing anything:

  ```bash
  adb shell getprop ro.product.device
  # must print: LT4901
  ```

If it prints a different model, **stop**. This image is not portable to other tablets.

## Computer

- Windows 10/11 (x64), macOS 12 or newer, or a modern 64-bit Linux desktop.
- **10 GB free disk space** (3.73 GB image, ~1.2 GB compressed download, plus temporary files).
- Administrator / `sudo` access to install USB drivers and platform tools.
- A reliable USB **data** cable. Prefer a USB 2.0 port on the PC; some USB 3 hubs cause `fastboot` disconnects.

## Tablet

- Charged to **at least 50%**.
- Bootloader **unlockable and unlocked** — see [02-unlock-bootloader.md](02-unlock-bootloader.md).
- Developer options enabled, **USB debugging** on.
- All important data backed up. This process **always factory-resets** the tablet.
- A SIM card is optional. Calls/VoLTE need a compatible carrier (see [06-known-limits.md](06-known-limits.md)).

## Software used

| Tool | Why | Installed by |
|---|---|---|
| `adb` | talk to Android, check model/battery, reboot, install Open Camera | platform-tools |
| `fastboot` | flash `system_<slot>`, resize the logical partition, wipe, format metadata | platform-tools |
| `xz` / `7z` / `tar` | decompress the image | OS package / 7-Zip |
| USB driver | let Windows/macOS/Linux talk to the bootloader | Windows may install it; otherwise Google/LAVA driver |

You do **not** need WSL, e2fsprogs, debugfs, Java, Android Studio or a full SDK. The image is prebuilt.

## Before you start

1. Back up photos, documents, chats and app data.
2. Note your Wi‑Fi password and Google account details — you will need them on the tablet after the reset.
3. Close other phone/tablet tools (Samsung Odin, SP Flash Tool, other adb servers).
4. Keep the tablet connected directly to the PC, not through a hub, for the whole flash.
