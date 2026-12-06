# 02 — Unlock the bootloader (LAVA LT4901)

Unlocking is required to flash a GSI. **It erases all data.** Some carrier-locked units cannot be unlocked; if the unlock command is rejected, stop.

> After unlocking, **never relock** the bootloader while this image is installed. Verified boot would refuse the modified system image and the tablet would not boot.

## 1. Enable Developer options

1. Open **Settings → About tablet**.
2. Tap **Build number** seven times.
3. Enter your PIN/pattern if asked. A toast says “You are now a developer”.

## 2. Turn on the switches

Open **Settings → System → Developer options**:

- **OEM unlocking** → ON
- **USB debugging** → ON

If **OEM unlocking** is greyed out:

- Connect the tablet to the internet and sign in to a Google account.
- Wait a few minutes, reboot, and look again.
- Some carrier-locked units never allow it. In that case this image cannot be installed.

## 3. Connect and authorize

1. Connect the tablet to the PC with a USB data cable.
2. On the tablet, tap **Allow** on “Allow USB debugging?” (tick **Always allow**).
3. On the PC:

   ```bash
   adb devices
   ```

   Expected:

   ```
   <serial>    device
   ```

   `unauthorized` means you have not accepted the prompt; replug the cable and accept it.

## 4. Unlock

```bash
adb reboot bootloader
fastboot devices
```

Expected: one line ending in `fastboot`.

Then:

```bash
fastboot flashing unlock
```

If that command is not supported, try:

```bash
fastboot oem unlock
```

The tablet shows an unlock warning. **Confirm on the tablet** with the volume keys to select **Unlock** and the power button to accept. The tablet wipes itself and reboots.

## 5. Verify

```bash
adb reboot bootloader
fastboot getvar unlocked
```

Expected:

```
unlocked: yes
```

If it says `no`, the unlock did not take. Repeat the unlock command and the on-tablet confirmation.

## 6. Continue

Leave the tablet in Android (not the bootloader). The flash script will reboot it to **fastbootd** itself. See [03-flash.md](03-flash.md).

## Notes

- The unlock warning screen on every boot is normal. Do not relock to hide it.
- Unlocking may void the warranty.
- Do not use “OEM lock” / “fastboot flashing lock” after this install.
