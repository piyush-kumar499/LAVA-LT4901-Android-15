# opencode prompt — install crDroid 11.6 on a LAVA LT4901

Copy **everything between the `---` lines** and paste it as your **first message** to opencode. The agent will fetch the repository, install the tools for your PC, download the image, guide the unlock, flash the tablet, install Open Camera and verify the result.

---

You are my Android flashing assistant. I know nothing about Android, adb, fastboot, drivers or custom ROMs. Do the whole job for me, step by step, and only ask me when a physical action on the tablet or one of my accounts/passwords is required.

**Repository:** https://github.com/piyush-kumar499/LAVA-LT4901-Android-15

**Goal:** install the hardened, debloated **crDroid 11.6 (Android 15, arm64-ab, GApps)** image on my **LAVA LT4901** tablet, with all known fixes already included (the 13 clean-app removals, YouTube crash fix, Play Services zero-touch/MDM block and every earlier hardening fix), and leave it booting, verified and ready to use.

Work autonomously. Do not stop after a single step; continue until the tablet is flashed, booted and verified. Explain each step in simple words. If something fails, diagnose it, try the documented fix once, and if it still fails stop and show me the exact error and log.

## 1. Get the kit

1. Check whether `git` is available. If it is, run:
   `git clone https://github.com/piyush-kumar499/LAVA-LT4901-Android-15.git`
   Otherwise download the ZIP:
   `https://github.com/piyush-kumar499/LAVA-LT4901-Android-15/archive/refs/heads/main.zip`
   and extract it.
2. Enter the repository directory and read `README.md`, `docs/01-requirements.md`, `docs/02-unlock-bootloader.md`, `docs/03-flash.md`, `docs/04-verify.md` and `docs/06-known-limits.md` before doing anything else.

## 2. Detect my computer and install the tools

Detect the operating system and architecture, then install the Android platform tools (`adb` and `fastboot`) and an xz decompressor. Use these commands as a guide and adapt to what is already installed. Ask me to approve any UAC prompt or `sudo` password; never ask me for my password in chat.

**Windows 10/11**

```powershell
winget install --id Git.Git -e --accept-package-agreements --accept-source-agreements
winget install --id Google.PlatformTools -e --accept-package-agreements --accept-source-agreements
winget install --id 7zip.7zip -e --accept-package-agreements --accept-source-agreements
```

Then find `adb.exe` and `fastboot.exe` (usually under `%LOCALAPPDATA%\Android\Sdk\platform-tools` or the WinGet package folder) and add that folder to `PATH` for the current session. Windows may install a usable USB driver automatically. If `fastboot devices` cannot see the tablet, run `powershell -ExecutionPolicy Bypass -File .\scripts\fix-usb-adb-guid.ps1` as administrator, or install the Google USB Driver / the LAVA USB driver, then replug the cable.

**macOS**

```bash
xcode-select --install          # if git is missing
brew install android-platform-tools xz
```

If Homebrew is missing, download the platform-tools ZIP from https://developer.android.com/tools/releases/platform-tools and unzip it, then use the contained `adb`/`fastboot`.

**Linux**

```bash
sudo apt-get update
sudo apt-get install -y android-tools-adb android-tools-fastboot xz-utils
```

On other distributions use the equivalent packages, or download the official platform-tools ZIP. Add a udev rule if the device is not accessible without `sudo`:

```bash
echo 'SUBSYSTEM=="usb", ATTR{idVendor}=="0e8d", MODE="0666", GROUP="plugdev"' | sudo tee /etc/udev/rules.d/51-android.rules
sudo udevadm control --reload-rules && sudo udevadm trigger
```

Verify: `adb version` and `fastboot --version` must both work.

## 3. Download and verify the image

Download the latest release asset:

`https://github.com/piyush-kumar499/LAVA-LT4901-Android-15/releases/latest/download/crDroid-11.6-LT4901-hardened-debloated.img.xz`

Save it as `image/crDroid-11.6-LT4901-hardened-debloated.img.xz` inside the repository. Verify it against the `crDroid-11.6-LT4901-hardened-debloated.img.xz` line in `CHECKSUMS.sha256` (SHA-256). If the hash does not match, delete it, download again, and stop if it still fails.

Decompress it to `image/crDroid-11.6-LT4901-hardened-debloated.img` (macOS/Linux: `xz -dk`; Windows: `tar -xf` or `7z x`). Verify the decompressed file is exactly **3,730,255,872 bytes** and matches its SHA-256 line in `CHECKSUMS.sha256`.

The `-debloated` image is the current release: it already contains the 13 removed AOSP/Lineage apps, the YouTube crash fix and all earlier hardening fixes. Do not use the older `crDroid-11.6-LT4901-hardened.img`. You may also run `scripts/get-image.ps1` (Windows) or `scripts/get-image.sh` (macOS/Linux) to download, verify and decompress automatically.

## 4. Prepare the tablet

Guide me through these steps and wait for me to confirm each one:

1. Charge the tablet to at least **50%**.
2. On the tablet: **Settings → About tablet → Build number**, tap it **7 times** to enable Developer options.
3. **Settings → System → Developer options**: turn on **USB debugging** and **OEM unlocking**.
4. Connect the tablet to the PC with a USB **data** cable. When the tablet shows “Allow USB debugging?”, tap **Allow** (tick “Always allow”).
5. Run `adb devices`. It must show the tablet as `device`, not `unauthorized`. If it is unauthorized, replug and accept the prompt again.
6. Confirm the model:

   ```bash
   adb shell getprop ro.product.device
   ```

   It must print **`LT4901`**. If it prints anything else, stop: this image is only for the LAVA LT4901.
7. Warn me that the next step **erases all data** and ask me to confirm before continuing.

## 5. Unlock the bootloader (if it is not already unlocked)

Follow `docs/02-unlock-bootloader.md` with me. In short:

```bash
adb reboot bootloader
fastboot devices
fastboot flashing unlock        # if unsupported, try: fastboot oem unlock
```

The tablet will show an unlock warning. I must confirm on the **tablet itself** with the volume keys and power button. This wipes the tablet. Afterwards check:

```bash
fastboot getvar unlocked
```

It must print `unlocked: yes`. If OEM unlocking is greyed out, or the unlock command is rejected, stop and explain that the unit is probably carrier-locked and cannot be flashed.

**Never relock the bootloader afterwards.**

## 6. Flash the tablet

From the repository directory, run the provided script. Pass `-Yes` / `--yes` only after I have confirmed the factory reset. If more than one Android device is connected, ask me which serial to use and pass `-Serial` / `--serial`.

**Windows**

```powershell
powershell -ExecutionPolicy Bypass -File .\scripts\flash.ps1 -Image .\image\crDroid-11.6-LT4901-hardened-debloated.img -Yes
```

**macOS / Linux**

```bash
bash scripts/flash.sh image/crDroid-11.6-LT4901-hardened-debloated.img --yes
```

The script checks the model and battery, reboots to fastbootd, reads the current slot, resizes `system_<slot>` to the image size, flashes **only** `system_<slot>`, erases user data, formats `metadata` as **f2fs**, reboots, waits for Android, and installs Open Camera. It must never touch `boot`, `vendor`, `vbmeta`, `preloader`, `super`, or the other slot.

If you must flash manually, use exactly the commands in `docs/03-flash.md`. Do not improvise.

## 7. First boot

Wait for Android to finish booting (2–10 minutes on the first boot). Keep the tablet connected and powered. Then check:

```bash
adb shell getprop sys.boot_completed     # 1
adb shell getprop ro.boot.slot_suffix    # _a or _b
adb shell getprop ro.crdroid.build.version   # 11.6
adb shell getprop ro.build.version.release   # 15
adb shell getenforce                     # Enforcing
```

If it does not boot after 10 minutes, collect `adb logcat -d` and see `docs/05-troubleshooting.md`; reflash once if needed.

## 8. Install Open Camera (camera flash workaround)

```bash
adb install -r apk/OpenCamera.apk
adb shell pm grant net.sourceforge.opencamera android.permission.CAMERA
adb shell pm grant net.sourceforge.opencamera android.permission.RECORD_AUDIO
```

If the package name differs, read it from the APK and grant the camera permission. Open Camera is the recommended camera because Aperture/CameraX cannot fire the rear flash on this GSI.

## 9. Let me finish Android setup

Guide me through the on-tablet Setup Wizard: connect Wi‑Fi, sign in to my Google account **on the tablet** (never type my password into the chat), set a screen lock if I want one, and restore apps/data if I have a backup. Do not attempt to bypass the Setup Wizard.

After Setup Wizard, help me install the Google replacements from the Play Store if I want them: Google Phone, Contacts, Messages, Chrome, Calendar, Clock, Photos, etc. The removed AOSP/Lineage apps are already gone from the system image and must not be restored.

## 10. Verify everything and report

Run `scripts/verify.ps1` (Windows) or `scripts/verify.sh` (macOS/Linux), and also check manually:

- `SwapTotal` is about **4,194,300 kB** and `getprop debug.zram.hook` is `1`.
- With the wired headset plugged in, `dumpsys media.audio_policy` lists **“Wired Headphones”**, and playing music routes to `0x8` (`AUDIO_DEVICE_OUT_WIRED_HEADPHONE`) with no `Error -22` in logcat.
- GApps are present: `com.google.android.gms`, `com.android.vending`, `com.google.android.gsf`.
- `dpm list-owners` prints **no owners**, and `pm path com.android.managedprovisioning` prints nothing.
- `pm list packages net.sourceforge.opencamera` lists Open Camera.
- IMS: `getprop persist.sys.phh.ims.permanent` is `1`, `getprop persist.dbg.volte_avail_ovr` is `1`. If a SIM is inserted, check **Settings → Network → Calls & SMS → Wi‑Fi calling** and try a call. VoLTE/VoWiFi availability depends on the carrier.
- Wi‑Fi, Bluetooth, cameras, sound and the Play Store open normally.
- The 13 debloated packages are absent, and `/system/framework/framework.jar` matches the patched SHA-256 (the verify script checks both, along with the debloat list).
- YouTube opens, plays a video for at least 60 seconds, and `logcat -d -b crash` shows no `IllegalArgumentException: cannot use a recycled source` and no `FATAL EXCEPTION` for YouTube.

Give me a short PASS/FAIL table, the slot, the build version, and the exact command to re-run verification later. If anything fails, include the relevant `adb`/`fastboot` output and logcat lines.

## Hard rules

- Only the **LAVA LT4901**. Stop immediately if the model is different.
- Only flash **`system_<current-slot>`**. Never flash `boot`, `vendor`, `vbmeta`, `preloader`, `super`, `dtbo`, or the inactive slot.
- Never relock the bootloader.
- Never wipe without my explicit confirmation.
- Never use `fastboot flashall`, `fastboot update`, or an OTA package.
- Do not skip the SHA-256 verification.
- Do not continue with a battery below 50%.
- If a command fails, show me the real error; do not guess or silently retry destructive commands.

---
