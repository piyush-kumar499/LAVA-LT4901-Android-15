# 07 - What is in the image

The image is a modified **crDroid 11.6 GSI** (`arm64-ab`, GApps, Android 15). Every change was made offline to the `system` partition, because the tablet runs as `ro.build.type=user` with `ro.debuggable=0` - there is no root and no `adb root`.

## Base

| Item | Value |
|---|---|
| ROM | crDroid 11.6 GSI (TrebleDroid-based) |
| Android | 15 (SDK 35) |
| ABI | arm64-v8a + armeabi-v7a (`arm64-ab`) |
| Variant | GApps |
| Build type | `user` at runtime (`ro.build.type=user`, `ro.debuggable=0`, `ro.secure=1`) |
| Root | none: no `su`, no `adb root`; `ro.adb.secure=0`, so adb connects without an authorisation prompt after a wipe |
| Size | 3,730,255,872 bytes |
| Partition | `system_<current-slot>` |

## Fixes applied

### 1. Wired headset routes to the headset, not the speaker

The MTK audio HAL was denied permission to read the jack state, so the policy never activated the wired-headphone output. One SELinux rule is appended to `/system/etc/selinux/plat_sepolicy.cil`:

```
(allow mtk_hal_audio sysfs (file (ioctl read getattr lock map open watch watch_reads)))
```

Media now routes to `AUDIO_DEVICE_OUT_WIRED_HEADPHONE` (`0x8`).

### 2. zRAM restored to 4 GB

The vendor default is about 2 GB. An init hook at the end of `/system/etc/init/hw/init.rc` sets up a 4 GB zRAM device on `zygote-start`:

- `swapoff`, reset, `comp_algorithm lz4`, `disksize 4294967296`, `swapon_all /system/etc/fstab.zram`
- `/system/etc/fstab.zram` is added with the `system_file` label.
- Result: `SwapTotal: 4,194,300 kB`, `debug.zram.hook=1`, `debug.zram.stage=done`.

### 3. No MDM / zero-touch enrolment

- `ManagedProvisioning` and its generated RRO overlay are removed, so the tablet cannot silently become managed.
- `/system/etc/hosts` blocks the zero-touch endpoints:

  ```
  0.0.0.0  zero-touch.googleapis.com
  0.0.0.0  deviceprovisioning.googleapis.com
  0.0.0.0  androidmanagement.googleapis.com
  ```

- `dpm list-owners` reports no owners.
- Google Play Services cannot auto-provision or factory-reset the tablet through zero-touch: the endpoints are blocked by `hosts` and ManagedProvisioning is absent. (Background `Enterprise` zero-touch attempts may still appear in logcat as failed lookups.)

### 4. Bluetooth system audio HAL off (`sysbta`)

`persist.bluetooth.system_audio_hal.enabled` is rewritten from `true` to a non-true value of the same length (`0000`) in `/system/build.prop`, which keeps the vendor A2DP provider working instead of the AIDL HAL. The verifier only requires that the value is not `true`.

### 5. PHH IMS / VoLTE / VoWiFi stack for Android 15

The base 11.6 GSI ships the floss-IMS overlay and the `vndk.rc` trigger but **not** the privileged IMS app, so IMS never attaches. The image adds the exact stack proven on 12.12:

| Path | Purpose |
|---|---|
| `/system/priv-app/me.phh.ims/me.phh.ims.apk` | PHH IMS app (API 33 target, minSdk 32, no native libs) |
| `/system/etc/permissions/privapp-permissions-me.phh.ims.xml` | privileged-permission whitelist |
| `/system/bin/resetprop_phh` | property helper used by the boot hook |
| `/system/etc/init/ims-permanent.rc` | sets the floss-IMS properties on boot |
| `/system/product/overlay/treble-overlay-telephony-floss-ims.apk` | static RRO selecting `me.phh.ims` as the MMTEL package |

Whether VoLTE/VoWiFi registers still depends on the carrier (see [06-known-limits.md](06-known-limits.md)).

### 6. AVB tail neutralised

Modifying the ext4 image invalidates the stock AVB hash tree/footer. The builder zeroes the stale tail so dm-verity does not reject the image and the tablet boots with SELinux **Enforcing**. The bootloader stays unlocked.

### 7. Debloated image (no AOSP/Lineage pre-installed apps) - current release

The current release image deletes 13 pre-installed app folders from the system image (AudioFX,
Browser, Calculator, Calendar, Camera, Clock, Contacts, Phone/Dialer, Gallery2, Glimpse, Messaging,
Recorder, Music) so they stay gone after a factory reset and after flashing. IMS (`me.phh.ims`),
Files, providers, GMS/Play Store and all fixes above are kept. Google replacements are installed
manually from the Play Store after setup. Details, hash and verification:
[08-debloated-image.md](08-debloated-image.md).

### 8. YouTube crash fix (framework patch) - current release

A buggy `MediaMetadata$Builder.scaleBitmap` in the system `framework.jar` recycled the caller's
source bitmap, so YouTube crashed with `cannot use a recycled source in createBitmap` when the same
artwork was used under two metadata keys. One `Bitmap.recycle()` call in `classes2.dex` is replaced
with NOPs, the DEX/ZIP checksums and `.fsv_meta` are updated, and only those two system files change
(8 4 KiB blocks). YouTube 21.51.370 played a 4K video for over 2 minutes with zero crashes.
Details and evidence: [09-youtube-fix.md](09-youtube-fix.md).

### Release asset

The current release asset is `crDroid-11.6-LT4901-hardened-debloated.img.xz` (release
`v11.6-hardened-debloated`). It contains all of the changes above (items 1-8). The original release
(`v11.6-hardened`, `crDroid-11.6-LT4901-hardened.img.xz`) is kept unchanged for reference and lacks
the debloat and YouTube fix.

## Not changed

- `boot`, `vendor`, `vbmeta`, `preloader`, `super`, `dtbo` and the other slot are untouched.
- No root, no `su`, no `adb root`.
- No OTA support.

## Rebuilding

The base image builder lives in the private development tree (`scripts/build-hardened-11.6.sh`).
End users do not need it; the release asset is the finished image. The YouTube framework patch is
reproducible with `diagnostics/youtube-fix/patch_framework_yt.py`, and the debloat verification is
reproducible with `diagnostics/verify_debloat.py`.
