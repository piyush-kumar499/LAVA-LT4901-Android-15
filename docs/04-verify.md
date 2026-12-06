# 04 — Verify the install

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
| No MDM | `adb shell dpm list-owners` | `no owners` |
| ManagedProvisioning | `adb shell pm path com.android.managedprovisioning` | empty |
| Open Camera | `adb shell pm list packages net.sourceforge.opencamera` | package found |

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

   It must include a **“Wired Headphones”** port.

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

Then check **Settings → Network & internet → SIMs → Calls & SMS → Wi‑Fi calling** and make a test call.

VoLTE/VoWiFi support depends on the carrier and its provisioning. The image includes the PHH IMS stack and the MTK RIL override; it cannot make an unsupported carrier support IMS.

## Hardware

- Wi‑Fi: turn on, connect to a network, load a page.
- Bluetooth: pair with a speaker/earbuds and play audio.
- Cameras: open **Open Camera**; take a rear-camera photo with flash set to **On**.
- Speakers/microphone: play a video, record a voice note.
- Touch, buttons, charging.

## Optional

- `adb shell getprop ro.boot.verifiedbootstate` — `green` is expected on the reference units.
- `adb shell getprop ro.build.type` — `userdebug`.
- `adb shell getprop ro.debuggable` — `1` (base GSI; no `su` binary is installed).

If something fails, see [05-troubleshooting.md](05-troubleshooting.md).
