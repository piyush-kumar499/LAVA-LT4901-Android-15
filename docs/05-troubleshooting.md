# 05 — Troubleshooting

## `adb` or `fastboot` is not recognised

Install Android platform-tools and add its folder to `PATH`.

- Windows: `winget install --id Google.PlatformTools -e`
- macOS: `brew install android-platform-tools`
- Linux: `sudo apt-get install -y android-tools-adb android-tools-fastboot`

Then open a **new** terminal and check `adb version` / `fastboot --version`.

## `adb devices` shows `unauthorized`

1. Unlock the tablet.
2. Replug the USB cable.
3. Tap **Allow** on “Allow USB debugging?” (tick **Always allow**).
4. If the prompt never appears: **Developer options → Revoke USB debugging authorisations**, replug, and try again.

## `adb devices` is empty

- Use a **data** cable, not a charge-only cable.
- Try another USB port (prefer USB 2.0, directly on the PC).
- On Windows, install the Google USB Driver or the LAVA driver. Running
  `scripts/fix-usb-adb-guid.ps1` as administrator can repair a broken ADB interface.
- On Linux, add the udev rule from the prompt/docs and replug.
- Make sure no other program (SP Flash Tool, Odin, another adb server) is holding the device.

## `fastboot devices` is empty

- The tablet must be in **fastbootd**: `adb reboot fastboot`. If it is in the black bootloader screen, run `fastboot reboot fastboot` (or select **Enter fastboot** with the volume keys).
- Windows: install the bootloader/fastboot driver. Device Manager usually shows an unknown “Android” device until the driver is installed.
- Try a different cable/port. Some USB 3 hubs disconnect during large writes.

## `fastboot getvar unlocked` says `no`

The bootloader is still locked. Repeat [02-unlock-bootloader.md](02-unlock-bootloader.md). If `fastboot flashing unlock` is rejected, the unit is probably carrier-locked and cannot be flashed.

## `Not enough space to resize partition`

The `super` partition is full. Check:

```bash
fastboot getvar partition-size:super
```

This image needs a `system` partition of **3,730,255,872 bytes**. Other dynamic partitions may need shrinking, or the tablet may already have a larger system image. Do not delete partitions you do not understand; ask for help with the exact `fastboot getvar all` output.

## `fastboot flash` fails part-way

- Reconnect the cable and run the flash again. A failed sparse write leaves the slot incomplete, so the tablet will not boot until a successful flash.
- Confirm you are flashing `system_<current-slot>` and **not** the inactive slot.
- Do not flash `boot`, `vendor`, `vbmeta` or `preloader`.

## Tablet boot loops after flashing

Most common cause: `metadata` was left raw. Fix:

```bash
adb reboot fastboot
fastboot format:f2fs metadata
fastboot reboot
```

If it still loops, re-run the flash script (it wipes and formats metadata). If `adb` is unavailable, use the bootloader’s **fastbootd** entry and repeat.

## Virtual RAM is still ~2 GB

```bash
adb shell grep SwapTotal /proc/meminfo       # should be 4194300 kB
adb shell getprop debug.zram.hook             # 1
adb shell getprop debug.zram.stage            # done
```

If the values are missing, the tablet is running an older image. Flash the current `crDroid-11.6-LT4901-hardened-debloated.img`.

## Wired headset still plays through the speaker

1. Confirm the current image is installed: `adb shell tail -c 120 /system/etc/selinux/plat_sepolicy.cil` must contain `allow mtk_hal_audio sysfs`.
2. Check the jack is detected: `adb shell cat /sys/bus/platform/drivers/pmic-codec-accdet/state` (non-zero when plugged).
3. Check APM lists **“Wired Headphones”** and logcat has no `Error -22 while setting connected state`.
4. Replug the headset firmly; a partly inserted plug can be detected and then dropped.

## Calls fail / VoLTE does not attach

- The image includes the PHH IMS stack. Check:

  ```bash
  adb shell getprop persist.sys.phh.ims.permanent    # 1
  adb shell getprop persist.dbg.volte_avail_ovr      # 1
  ```

- Confirm the carrier supports VoLTE and the SIM is provisioned for it.
- Check the APN in **Settings → Network → SIMs → Access Point Names**. Do not add a “PHH IMS” APN; use the carrier’s normal APN.
- Toggle **Wi‑Fi calling** in **Calls & SMS**.
- VoLTE/VoWiFi is carrier-dependent; it cannot be guaranteed on every network.

## Open Camera is missing

```bash
adb install -r apk/OpenCamera.apk
adb shell pm grant net.sourceforge.opencamera android.permission.CAMERA
adb shell pm grant net.sourceforge.opencamera android.permission.RECORD_AUDIO
```

If the Play Store later updates Open Camera, that is fine.

## Play Store says the device is not certified / Play Integrity fails

This is a GSI limitation. The device is not Play Protect certified and cannot pass Play Integrity/strong attestation. Basic Google apps and the Play Store still work; banking apps that require integrity may not. See [06-known-limits.md](06-known-limits.md).

## The tablet is stuck on the bootloader warning

Wait 10 seconds; it continues automatically. If it stays forever, the system image is missing or corrupt — reflash `system_<slot>`.

## I forgot to back up

There is no recovery after a factory reset. Stop and back up before flashing.
