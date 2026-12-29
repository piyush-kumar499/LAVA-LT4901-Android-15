#!/usr/bin/env bash
# flash.sh - flash the hardened crDroid 11.6 (Android 15) image to a LAVA LT4901.
#
# Usage:
#   bash scripts/flash.sh image/crDroid-11.6-LT4901-hardened-debloated.img --yes
#
# Options:
#   --image <path>    image to flash (or pass it as the first argument)
#   --serial <serial> target a specific device
#   --yes             skip the interactive wipe confirmation
#   --skip-camera     do not install Open Camera after boot
#
# WARNING: this ALWAYS erases all user data. It only writes system_<current-slot>
# and never touches boot, vendor, vbmeta, preloader, super, dtbo or the other slot.

set -u

EXPECTED_SIZE=3730255872
IMAGE=""
SERIAL=""
ASSUME_YES=0
SKIP_CAMERA=0

while [ $# -gt 0 ]; do
    case "$1" in
        --image) IMAGE="$2"; shift 2 ;;
        --serial) SERIAL="$2"; shift 2 ;;
        --yes|-y) ASSUME_YES=1; shift ;;
        --skip-camera) SKIP_CAMERA=1; shift ;;
        -h|--help) sed -n '2,14p' "$0"; exit 0 ;;
        *) if [ -z "$IMAGE" ]; then IMAGE="$1"; shift; else echo "unknown argument: $1" >&2; exit 2; fi ;;
    esac
done

say() { printf '%s\n' "$*"; }
step() { printf '\n=== %s ===\n' "$*"; }
ok() { printf '  [OK] %s\n' "$*"; }
warn() { printf '  [WARN] %s\n' "$*"; }
die() { printf '  [FAIL] %s\n' "$*" >&2; exit 1; }

[ -n "$IMAGE" ] || die "no image. Usage: bash scripts/flash.sh image/crDroid-11.6-LT4901-hardened-debloated.img --yes"
[ -f "$IMAGE" ] || die "image not found: $IMAGE"
command -v adb >/dev/null 2>&1 || die "adb not found. Install platform-tools."
command -v fastboot >/dev/null 2>&1 || die "fastboot not found. Install platform-tools."

# Optional: exact size check (portable stat).
if size=$(wc -c < "$IMAGE" 2>/dev/null); then
    size=$(echo "$size" | tr -d ' ')
    say "=== LAVA LT4901 : crDroid 11.6 hardened flash ==="
    say "  image: $IMAGE"
    say "  size:  $size bytes"
    if [ "$size" != "$EXPECTED_SIZE" ]; then
        warn "size is not the tested $EXPECTED_SIZE bytes; make sure this is the LT4901 image"
    else
        ok "image size matches the tested release"
    fi
else
    die "cannot read image size"
fi

printf '\nThis will ERASE ALL DATA on the tablet.\n'
printf 'The bootloader must already be unlocked.\n'
if [ "$ASSUME_YES" -ne 1 ]; then
    printf 'Type WIPE to continue: '
    read -r answer
    [ "$answer" = "WIPE" ] || die "aborted by user"
fi

adb_cmd() { if [ -n "$SERIAL" ]; then adb -s "$SERIAL" "$@"; else adb "$@"; fi; }
fb_cmd()  { if [ -n "$SERIAL" ]; then fastboot -s "$SERIAL" "$@"; else fastboot "$@"; fi; }

step "1/8 device and fastbootd"
adb_list=$(adb devices | awk '$2=="device"{print $1}')
fb_list=$(fastboot devices 2>/dev/null | awk '$2=="fastboot"{print $1}')
all_serials=$(printf '%s\n%s\n' "$adb_list" "$fb_list" | sed '/^$/d' | sort -u)

if [ -n "$SERIAL" ]; then
    printf '%s\n' "$all_serials" | grep -qx "$SERIAL" || die "serial '$SERIAL' is not connected"
elif [ "$(printf '%s\n' "$all_serials" | sed '/^$/d' | wc -l | tr -d ' ')" = "1" ]; then
    SERIAL=$(printf '%s\n' "$all_serials" | sed '/^$/d' | head -1)
elif [ -z "$all_serials" ]; then
    die "no adb or fastboot device. Unlock the tablet, use a data cable, accept the USB debugging prompt."
else
    die "multiple devices connected; pass --serial <serial>"
fi
export ANDROID_SERIAL="$SERIAL"
ok "target device: $SERIAL"

if printf '%s\n' "$adb_list" | grep -qx "$SERIAL"; then
    model=$(adb_cmd shell getprop ro.product.device | tr -d '\r')
    [ "$model" = "LT4901" ] || die "device model is '$model', expected LT4901. Refusing to flash."
    ok "device model is LT4901"

    battery=$(adb_cmd shell dumpsys battery | tr -d '\r' | awk -F: '/level:/{gsub(/ /,"",$2);print $2;exit}')
    [ -n "$battery" ] || battery=100
    [ "$battery" -ge 50 ] || die "battery is ${battery}%; charge to at least 50%."
    ok "battery is ${battery}%"

    say "  rebooting to fastbootd..."
    adb_cmd reboot fastboot >/dev/null 2>&1
    for i in $(seq 1 60); do
        if fastboot -s "$SERIAL" devices 2>/dev/null | awk '$2=="fastboot"{print $1}' | grep -qx "$SERIAL"; then break; fi
        sleep 2
    done
    fastboot -s "$SERIAL" devices 2>/dev/null | awk '$2=="fastboot"{print $1}' | grep -qx "$SERIAL" \
        || die "fastbootd did not appear; reconnect USB and retry."
    ok "fastbootd is up"
else
    ok "device already in fastboot/fastbootd"
fi

if fb_cmd getvar is-userspace 2>&1 | grep -q 'is-userspace: *no'; then
    say "  in bootloader; switching to fastbootd..."
    fb_cmd reboot fastboot >/dev/null 2>&1
    sleep 5
    fb_cmd devices >/dev/null 2>&1
    ok "fastbootd is up"
fi

step "2/8 slot, unlock state, partition size"
slot_out=$(fb_cmd getvar current-slot 2>&1)
current_slot=$(printf '%s\n' "$slot_out" | sed -n 's/^current-slot: *\([ab]\).*/\1/p' | head -1)
[ -n "$current_slot" ] || die "could not read current-slot"
ok "current slot: $current_slot"

unlock_out=$(fb_cmd getvar unlocked 2>&1)
if printf '%s\n' "$unlock_out" | grep -q 'unlocked: *yes'; then
    ok "bootloader is unlocked"
elif printf '%s\n' "$unlock_out" | grep -q 'unlocked: *no'; then
    die "bootloader is locked. Unlock it first (docs/02-unlock-bootloader.md)."
else
    warn "could not confirm unlock state"
fi

part="system_$current_slot"
size_out=$(fb_cmd getvar "partition-size:$part" 2>&1)
part_size=0
raw=$(printf '%s\n' "$size_out" | sed -n 's/.*partition-size:[^:]*: *\([0-9a-fA-Fx]*\).*/\1/p' | head -1)
if [ -n "$raw" ]; then
    case "$raw" in
        0x*|0X*) part_size=$((raw)) 2>/dev/null || part_size=0 ;;
        *) part_size=$raw 2>/dev/null || part_size=0 ;;
    esac
fi
if [ "$part_size" -lt "$EXPECTED_SIZE" ]; then
    say "  $part is $part_size bytes; resizing to $EXPECTED_SIZE"
    fb_cmd resize-logical-partition "$part" "$EXPECTED_SIZE" || die "resize failed; the super partition may be full."
    ok "resized $part"
else
    ok "partition is large enough ($part_size bytes)"
fi

step "3/8 flash $part"
say "  this takes about 2-4 minutes..."
fb_cmd flash "$part" "$IMAGE" || die "flash failed. Do not flash boot/vbmeta/vendor."
ok "flashed $part"

step "4/8 erase user data"
fb_cmd -w || die "fastboot -w failed; do not boot the tablet as-is."
ok "user data erased"

step "5/8 format metadata as f2fs"
if fb_cmd format:f2fs metadata; then ok "metadata formatted as f2fs"; else warn "metadata format failed; the image may still fix it on first boot"; fi

step "6/8 reboot"
fb_cmd reboot || die "reboot failed"
ok "reboot sent"

step "7/8 wait for Android"
say "  first boot can take 2-10 minutes..."
booted=0
for i in $(seq 1 180); do
    if adb -s "$SERIAL" devices 2>/dev/null | awk '$2=="device"{print $1}' | grep -qx "$SERIAL"; then
        b=$(adb -s "$SERIAL" shell getprop sys.boot_completed 2>/dev/null | tr -d '\r')
        if [ "$b" = "1" ]; then booted=1; break; fi
    fi
    sleep 5
done
[ "$booted" = "1" ] || die "Android did not boot within 15 minutes. Run 'adb logcat -d' and see docs/05-troubleshooting.md."
ok "Android booted"

step "8/8 Open Camera"
if [ "$SKIP_CAMERA" -eq 1 ]; then
    warn "skipped (--skip-camera)"
else
    root=$(cd "$(dirname "$0")/.." && pwd)
    apk=""
    for c in "$root/apk/OpenCamera.apk" "$root/apk/net.sourceforge.opencamera.apk"; do
        [ -f "$c" ] && apk="$c" && break
    done
    if [ -n "$apk" ]; then
        if adb -s "$SERIAL" install -r "$apk" | grep -q Success; then
            ok "Open Camera installed"
            adb -s "$SERIAL" shell pm grant net.sourceforge.opencamera android.permission.CAMERA >/dev/null 2>&1
            adb -s "$SERIAL" shell pm grant net.sourceforge.opencamera android.permission.RECORD_AUDIO >/dev/null 2>&1
            ok "camera permissions granted"
        else
            warn "Open Camera install failed; install it later from apk/OpenCamera.apk"
        fi
    else
        warn "apk/OpenCamera.apk not found"
    fi
fi

printf '\nDone. Next: bash scripts/verify.sh\n'
