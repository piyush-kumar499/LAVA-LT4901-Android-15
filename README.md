# LAVA LT4901 — crDroid 11.6 (Android 15) hardened installer

This repository installs a **tested, hardened crDroid 11.6 (Android 15, arm64-ab, GApps)** system image on the **LAVA LT4901** tablet. It contains every fix found during testing, so a freshly flashed tablet ends up in the same working state as the reference units.

> **Read this first:** flashing **erases all data** on the tablet, requires an **unlocked bootloader**, and is done at your own risk. Never relock the bootloader with this image. See [docs/06-known-limits.md](docs/06-known-limits.md).

---

## Easiest way — let an AI agent do everything

You do not need to know Android, adb, fastboot or drivers. An AI coding agent (opencode) can install the tools, download the image, guide the unlock, flash the tablet, install Open Camera, and verify everything.

1. Install **opencode** on your PC.
2. Open **[prompts/opencode-flash.md](prompts/opencode-flash.md)**, copy its **entire** contents, and paste it as the **first message** in opencode.
3. Connect the tablet with a USB cable and follow the agent's instructions. It will ask you only for things that must be done physically (unlocking, approving USB debugging, entering Wi‑Fi/Google credentials).

The prompt tells the agent the repository address, so it downloads everything itself.

---

## What you get

| Item | Detail |
|---|---|
| OS | crDroid 11.6 GSI, Android 15, arm64-ab, GApps |
| Build | `crdroid_gsi-userdebug 15 BP1A.250505.005` |
| Wired headset | Fixed: media routes to `AUDIO_DEVICE_OUT_WIRED_HEADPHONE`, not the speaker |
| zRAM | Restored to the stock **4 GB** (vendor default is ~2 GB) |
| Security/hardening | ManagedProvisioning removed, zero-touch endpoints blocked, sysbta off |
| Calls / IMS | PHH IMS + VoLTE/VoWiFi stack included; carrier support still required |
| Camera | Open Camera installed after first boot (works around the Aperture flash issue) |
| Boot | SELinux enforcing, AVB hash tail neutralised for the modified system image |

Full details: [docs/07-whats-in-the-image.md](docs/07-whats-in-the-image.md).

---

## Requirements

- **LAVA LT4901** only (`ro.product.device` must be `LT4901`).
- Windows 10/11, macOS 12+, or a modern Linux desktop.
- **10 GB free disk space** (image is 3.73 GB, plus the compressed download).
- A good USB data cable; USB 2.0 ports are often more reliable for flashing.
- Tablet charged to **at least 50%**.
- Bootloader **unlocked** (the agent guides you; see [docs/02-unlock-bootloader.md](docs/02-unlock-bootloader.md)).
- **Back up** anything you care about. The process always factory-resets the tablet.

---

## Manual quick start

1. **Download** the latest image from [Releases](https://github.com/piyush-kumar499/LAVA-LT4901-Android-15/releases) — `crDroid-11.6-LT4901-hardened.img.xz` — and verify it against `CHECKSUMS.sha256`.
2. **Decompress** it to `image/crDroid-11.6-LT4901-hardened.img`.
3. **Unlock** the bootloader: [docs/02-unlock-bootloader.md](docs/02-unlock-bootloader.md).
4. **Flash**:

   Windows:

   ```powershell
   powershell -ExecutionPolicy Bypass -File .\scripts\flash.ps1 -Image .\image\crDroid-11.6-LT4901-hardened.img -Yes
   ```

   macOS / Linux:

   ```bash
   bash scripts/flash.sh image/crDroid-11.6-LT4901-hardened.img --yes
   ```

5. **Verify** with [docs/04-verify.md](docs/04-verify.md) (or `scripts/verify.ps1` / `scripts/verify.sh`).
6. Install **Open Camera** from `apk/OpenCamera.apk` if the agent did not already do it.

Detailed manual guide: [docs/03-flash.md](docs/03-flash.md).

---

## Important rules

- Flash **only** `system_<current-slot>`. Never `boot`, `vendor`, `vbmeta`, `preloader`, `super`, or the other slot.
- **Never relock** the bootloader with this image.
- Do **not** accept OTA updates; they are not compatible with a GSI. Flash a newer image instead.
- The image is for the **LAVA LT4901** only. Flashing it on another model can brick the device.
- GSI limitations (VoLTE carrier support, Widevine L3/Play Integrity, camera flash) are explained in [docs/06-known-limits.md](docs/06-known-limits.md).

---

## Repository layout

```
README.md
CHECKSUMS.sha256
docs/            step-by-step guides and verification
prompts/         opencode single-prompt installer
scripts/         flash, verify and image-download helpers (Windows + macOS/Linux)
apk/             Open Camera
```

## Credits and licences

- crDroid / LineageOS / PHH TrebleDroid — GSI and device fixes.
- Open Camera — GPLv3, https://opencamera.org.uk/ and https://sourceforge.net/projects/opencamera/.
- See [NOTICE.md](NOTICE.md) for third-party notices.

This repository's scripts and documentation are provided under the MIT licence (see [LICENSE](LICENSE)). The system image contains third-party software under its own licences.
