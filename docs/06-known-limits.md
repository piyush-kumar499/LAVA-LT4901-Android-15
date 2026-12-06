# 06 — Known limits

This is a **Generic System Image (GSI)** running on a vendor Android 15 base. It is not the stock LAVA ROM, so a few things are outside its control.

## Calls / IMS

- The image includes the **PHH IMS / VoLTE / VoWiFi** stack and the MTK RIL override.
- Whether VoLTE or Wi‑Fi calling actually registers depends on the **carrier**, the SIM provisioning and the carrier’s IMS configuration.
- Data and SMS work independently of IMS. If calls fall back to 2G/3G, the carrier did not grant IMS to this device/ROM.
- Do not add a “PHH IMS” APN; use the carrier’s normal APN.

## Camera

- The vendor camera HAL advertises only `AE_MODE_OFF/ON`, with no `ON_AUTO_FLASH` / `ON_ALWAYS_FLASH`. **Aperture / CameraX cannot fire the rear flash.**
- **Open Camera** is installed and works with flash set to **On** or **Torch**.
- The rear camera is fixed-focus (`LENS_INFO_MINIMUM_FOCUS_DISTANCE = 0.0`); tap-to-focus cannot work.

## Google / Play Integrity

- The device is not Play Protect certified.
- **Basic** Google apps and the Play Store work.
- **Play Integrity / SafetyNet strong attestation fails**; banking, DRM and some games may refuse to run.
- Widevine is software/L3 only; HD streaming from some services may be limited.

## Updates

- There is **no OTA** for this GSI. Do not accept system updates.
- To update, flash a newer image from this repository.
- Security patches are frozen at the image build date.

## Bootloader

- The bootloader must stay **unlocked**.
- **Never relock it** with this image installed; verified boot will refuse the modified system and the tablet will not boot.
- The unlocked warning on every boot is normal.

## Device-specific features

- LAVA’s own “Halo”/MDM, virtual-RAM toggle, camera app and other stock extras are not present.
- ManagedProvisioning is intentionally removed so the tablet cannot silently become managed by an MDM.
- There is no `su` binary. The base GSI is `ro.build.type=userdebug` with `ro.debuggable=1`, so `adb root` may work; it is not required for any fix and can be left alone.
- Only one accelerometer is exposed by the vendor; auto-rotate works, but some sensor-dependent apps may behave differently.

## Storage and encryption

- `/data` is f2fs and encrypted normally.
- `/metadata` **must** be formatted as f2fs after the wipe; the flash script does this.

## Hardware that was verified

- Wi‑Fi, Bluetooth (A2DP), both cameras with Open Camera flash, speakers, microphone, wired headset, touch, buttons, charging, USB.
- Mobile data/SMS on a compatible SIM.
- VoLTE/VoWiFi only where the carrier supports it (tested on Airtel in the reference unit).
