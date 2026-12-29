# 04 - Verify the install

Run the automated checks first, then the short manual tests.

```bash
# macOS / Linux
bash scripts/verify.sh

# Windows
powershell -ExecutionPolicy Bypass -File .\scripts\verify.ps1
```

The scripts print PASS/FAIL and exit non-zero on failure.

## Core checks

| Check | Command | Expected |
|---|---|---|
| Boot finished | `adb shell getprop sys.boot_completed` | `1` |
| Slot | `adb shell getprop ro.boot.slot_suffix` | `_a` or `_b` |
| Build | `adb shell getprop ro.crdroid.build.version` | `11.6` |
| Android | `adb shell getprop ro.build.version.release` | `15` |
| SELinux | `adb shell getenforce` | `Enforcing` |
| zRAM | `adb shell grep SwapTotal /proc/meminfo` | `4194300 kB` |
| zRAM hook | `adb shell getprop debug.zram.hook` | `1` |
| zRAM stage | `adb shell getprop debug.zram.stage` | `done` |
| GApps | `adb shell pm list packages com.google.android.gms` | package found |
| Play Store | `adb shell pm list packages com.android.vending` | package found |
| Debloated apps | `adb shell pm list packages` | all 13 removed packages absent (see [08-debloated-image.md](08-debloated-image.md)) |
| YouTube fix | `adb shell sha256sum /system/framework/framework.jar` | starts with `161769d71d812f3bc0a9a31e0eb80c0c7f4df3068b5a0c69d381fe5124a691e5` |
| YouTube fix sidecar | `adb shell sha256sum /system/framework/framework.jar.fsv_meta` | starts with `531ccaa6a33a47ae39e0c0a2e82a92f64b194331fec9e618f9333365bb3a349b` |
| No MDM | `adb shell dpm list-owners` | `no owners` |
| ManagedProvisioning | `adb shell pm path com.android.managedprovisioning` | empty |
| Open Camera | `adb shell pm list packages net.sourceforge.opencamera` | package found |

The 13 packages that must be absent:

```
org.lineageos.audiofx
org.lineageos.jelly
com.android.calculator2
org.lineageos.etar
com.android.camera2
com.android.deskclock
com.android.contacts
com.android.dialer
com.android.gallery3d
org.lineageos.glimpse
com.android.messaging
org.lineageos.recorder
org.lineageos.twelve
```

## YouTube (quick check)

1. Open YouTube (version 21.51.370 or newer), play any video and leave it playing for a minute.
2. The video should keep playing with no "YouTube has stopped" dialog.
3. Check there is no crash:

   ```bash
   adb logcat -d -b crash -v time
   ```

   It should show no `IllegalArgumentException: cannot use a recycled source in createBitmap` and no `FATAL EXCEPTION` for `com.google.android.youtube`.

## Wired headset (the original bug)

1. Plug in a wired headset/aux cable.
2. Play music.
3. Check routing:

   ```bash
   adb shell dumpsys media.audio_flinger | grep -A2 "Output thread"
   ```

   The active thread must show:

   ```
   Output devices: 0x8 (AUDIO_DEVICE_OUT_WIRED_HEADPHONE)
   ```

   The speaker thread (`0x2`) must be in standby.

4. Check APM:

   ```bash
   adb shell dumpsys media.audio_policy | grep -A2 "Available output devices"
   ```

   It must include a **"Wired Headphones"** port.

5. Check there is no rejection:

   ```bash
   adb logcat -d | grep "while setting connected state"
   ```

   It must print nothing.

Sound must come only from the headset. System/notification sounds may still use the speaker; media must use the headset.

## Calls / IMS

With a SIM inserted:

```bash
adb shell getprop persist.sys.phh.ims.permanent   # 1
adb shell getprop persist.dbg.volte_avail_ovr     # 1
adb shell getprop persist.dbg.wfc_avail_ovr       # 1
```

Then check **Settings -> Network & internet -> SIMs -> Calls & SMS -> Wi-Fi calling** and make a test call.

VoLTE/VoWiFi support depends on the carrier and its provisioning. The image includes the PHH IMS stack and the MTK RIL override; it cannot make an unsupported carrier support IMS.

## Hardware

- Wi-Fi: turn on, connect to a network, load a page.
- Bluetooth: pair with a speaker/earbuds and play audio.
- Cameras: open **Open Camera**; take a rear-camera photo with flash set to **On**.
- Speakers/microphone: play a video, record a voice note.
- Touch, buttons, charging.

## Optional

- `adb shell getprop ro.boot.verifiedbootstate` - `green` is expected on the reference units.
- `adb shell getprop ro.build.type` - `user`.
- `adb shell getprop ro.debuggable` - `0` (no root or `adb root`).

If something fails, see [05-troubleshooting.md](05-troubleshooting.md).
