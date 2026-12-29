# 03 - Flash the image

> This erases all data. Complete [02-unlock-bootloader.md](02-unlock-bootloader.md) first.

## 1. Get the image

Download the latest release from [Releases](https://github.com/piyush-kumar499/LAVA-LT4901-Android-15/releases):

- Asset: `crDroid-11.6-LT4901-hardened-debloated.img.xz`
- Decompress to: `image/crDroid-11.6-LT4901-hardened-debloated.img`
- Expected size: **3,730,255,872 bytes**
- Verify the SHA-256 against `CHECKSUMS.sha256`.

Helpers (download, verify and decompress automatically):

```bash
# macOS / Linux
bash scripts/get-image.sh

# Windows
powershell -ExecutionPolicy Bypass -File .\scripts\get-image.ps1
```

The image already includes all fixes: the debloated app list, the YouTube crash fix, the MDM/zero-touch hosts block, PHH IMS, zRAM, wired-headset routing and the other hardening changes. See [08-debloated-image.md](08-debloated-image.md) and [09-youtube-fix.md](09-youtube-fix.md).

> The older `crDroid-11.6-LT4901-hardened.img` (release `v11.6-hardened`) does **not** include the debloat or YouTube fix. Always use the `-debloated` image.

## 2. Run the flash script

Make sure exactly one Android device is connected, or pass its serial.

**Windows**

```powershell
powershell -ExecutionPolicy Bypass -File .\scripts\flash.ps1 -Image .\image\crDroid-11.6-LT4901-hardened-debloated.img -Yes
```

Options:

- `-Serial <serial>` - choose a device when several are connected.
- `-Yes` - skip the interactive wipe confirmation (only after you have agreed to the factory reset).
- `-Image <path>` - use a different image file.

**macOS / Linux**

```bash
bash scripts/flash.sh image/crDroid-11.6-LT4901-hardened-debloated.img --yes
```

Options:

- `--serial <serial>`
- `--yes`
- `--image <path>` (or pass the image as the first argument)

The script:

1. Checks `adb`/`fastboot` and the tablet model (`LT4901`).
2. Checks the battery is at least 50%.
3. Reboots to **fastbootd**.
4. Reads `current-slot` and `unlocked`.
5. Resizes `system_<slot>` to `3,730,255,872` bytes if needed.
6. Flashes **only** `system_<slot>`.
7. Erases user data (`fastboot -w`).
8. Formats `metadata` as **f2fs** (required to avoid a boot loop).
9. Reboots and waits for Android.
10. Installs Open Camera and grants the camera/microphone permissions.

Expected time: about **3-6 minutes** for the flash, plus first boot.

## 3. Manual fallback

Use this only if the script cannot run. Replace `_b` with the slot reported by `getvar current-slot` (`_a` or `_b`).

```bash
adb reboot fastboot
fastboot devices
fastboot getvar current-slot
fastboot getvar unlocked           # must be: unlocked: yes
fastboot getvar partition-size:system_b
```

If the partition is smaller than `3730255872`:

```bash
fastboot resize-logical-partition system_b 3730255872
```

Flash:

```bash
fastboot flash system_b image/crDroid-11.6-LT4901-hardened-debloated.img
```

Wipe and fix metadata:

```bash
fastboot -w
fastboot format:f2fs metadata
```

Reboot:

```bash
fastboot reboot
```

> Use **fastbootd** (`adb reboot fastboot`), not the bootloader, for `system`. The bootloader cannot write logical partitions reliably on this device.
>
> Never flash `boot`, `vendor`, `vbmeta`, `preloader`, `super`, `dtbo`, or the other slot.

## 4. First boot

- Keep the tablet connected and powered.
- First boot takes 2-10 minutes.
- The "bootloader is unlocked" warning is normal.
- Do not interrupt the first boot.
- After the factory reset the image starts with `persist.sys.usb.config=adb` and `ro.adb.secure=0`, so `adb devices` should show the tablet as `device` without a new authorisation prompt.
- Complete Setup Wizard, then install the Google replacements you want from the Play Store (Google Phone, Contacts, Messages, Chrome, Calendar, Clock, Photos, etc.). The 13 removed AOSP/Lineage apps are already gone from the system image and stay gone after future resets.

Then continue with [04-verify.md](04-verify.md).
