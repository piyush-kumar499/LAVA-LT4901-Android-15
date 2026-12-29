#!/usr/bin/env bash
# verify.sh - verify a LAVA LT4901 running the hardened crDroid 11.6 image.
#
# Usage:
#   bash scripts/verify.sh
#   bash scripts/verify.sh --serial <serial>
#   bash scripts/verify.sh --timeout 0
#
# Exit code 0 = PASS, 1 = at least one check failed.

set -u

SERIAL=""
TIMEOUT=300
FAIL=0
WARN=0

while [ $# -gt 0 ]; do
    case "$1" in
        --serial) SERIAL="$2"; shift 2 ;;
        --timeout) TIMEOUT="$2"; shift 2 ;;
        -h|--help) sed -n '2,10p' "$0"; exit 0 ;;
        *) echo "unknown argument: $1" >&2; exit 2 ;;
    esac
done

pass() { printf '  [PASS] %s\n' "$*"; }
warn() { printf '  [WARN] %s\n' "$*"; WARN=$((WARN+1)); }
fail() { printf '  [FAIL] %s\n' "$*"; FAIL=$((FAIL+1)); }

command -v adb >/dev/null 2>&1 || { echo "  [FAIL] adb not found."; exit 1; }
[ -n "$SERIAL" ] && export ANDROID_SERIAL="$SERIAL"

sh_() { adb ${SERIAL:+-s "$SERIAL"} shell "$@" 2>/dev/null | tr -d '\r'; }

echo "=== LAVA LT4901 : crDroid 11.6 hardened verification ==="
adb version | head -1

if [ "$TIMEOUT" -gt 0 ]; then
    printf '  waiting for Android (up to %ss)...\n' "$TIMEOUT"
    booted=0
    i=0
    while [ "$i" -lt $((TIMEOUT/5)) ]; do
        if adb ${SERIAL:+-s "$SERIAL"} devices 2>/dev/null | awk '$2=="device"{print $1}' | grep -qx "${SERIAL:-.*}"; then
            [ "$(sh_ getprop sys.boot_completed)" = "1" ] && booted=1 && break
        fi
        i=$((i+1)); sleep 5
    done
    if [ "$booted" != "1" ]; then
        fail "Android did not report sys.boot_completed=1 within ${TIMEOUT}s"
        echo; echo "RESULT: FAIL ($FAIL failure(s), $WARN warning(s))"; exit 1
    fi
fi

count=$(adb devices | awk '$2=="device"' | wc -l | tr -d ' ')
if [ "$count" = "0" ]; then fail "no adb device (unauthorized or disconnected)"; echo; echo "RESULT: FAIL"; exit 1; fi
[ -z "$SERIAL" ] && [ "$count" -gt 1 ] && { fail "multiple adb devices; pass --serial <serial>"; echo; echo "RESULT: FAIL"; exit 1; }
pass "adb device connected"

model=$(sh_ getprop ro.product.device)
hw=$(sh_ getprop ro.hardware)
sdk=$(sh_ getprop ro.build.version.sdk)
release=$(sh_ getprop ro.build.version.release)
crdroid=$(sh_ getprop ro.crdroid.build.version)
boottype=$(sh_ getprop ro.build.type)
debug=$(sh_ getprop ro.debuggable)
enforce=$(sh_ getenforce)

[ "$model" = "LT4901" ] && pass "model is LT4901" || fail "model is '$model', expected LT4901"
[ "$hw" = "mt8786" ] && pass "hardware is mt8786" || warn "hardware is '$hw', expected mt8786"
[ "$sdk" = "35" ] && pass "Android SDK is 35 (Android 15)" || warn "Android SDK is '$sdk', expected 35"
[ "$release" = "15" ] && pass "Android release is 15" || warn "release is '$release', expected 15"
[ "$crdroid" = "11.6" ] && pass "crDroid build is 11.6" || warn "crDroid build is '$crdroid', expected 11.6"
[ "$boottype" = "user" ] && pass "ro.build.type=user" || warn "ro.build.type='$boottype'"
[ "$debug" = "0" ] && pass "ro.debuggable=0 (no root by design)" || warn "ro.debuggable='$debug'"
[ "$enforce" = "Enforcing" ] && pass "SELinux is Enforcing" || fail "SELinux is '$enforce', expected Enforcing"

[ "$(sh_ getprop sys.boot_completed)" = "1" ] && pass "sys.boot_completed=1" || fail "sys.boot_completed is not 1"
slot=$(sh_ getprop ro.boot.slot_suffix)
case "$slot" in _a|_b) pass "boot slot $slot" ;; *) warn "slot suffix '$slot'" ;; esac

mounts=$(sh_ mount)
meta=$(printf '%s\n' "$mounts" | grep -E ' on /metadata type ')
if [ -z "$meta" ]; then
    fail "/metadata is not mounted"
elif printf '%s\n' "$meta" | grep -q 'type tmpfs'; then
    fail "/metadata is tmpfs - boot-loop fix is NOT active"
elif printf '%s\n' "$meta" | grep -q 'type f2fs'; then
    pass "/metadata is f2fs"
else
    warn "/metadata mounted but unexpected"
fi
printf '%s\n' "$mounts" | grep -qE ' on /data type f2fs ' && pass "/data is f2fs" || warn "/data is not f2fs"

swap=$(sh_ cat /proc/meminfo | awk '/SwapTotal:/{print $2}')
if [ -n "$swap" ] && [ "$swap" -gt 4000000 ]; then
    pass "zRAM SwapTotal is $swap kB (~4 GB)"
elif [ -n "$swap" ]; then
    fail "zRAM SwapTotal is $swap kB, expected about 4194300 kB"
else
    fail "could not read SwapTotal"
fi
[ "$(sh_ getprop debug.zram.hook)" = "1" ] && pass "debug.zram.hook=1" || fail "debug.zram.hook is not 1"
[ "$(sh_ getprop debug.zram.stage)" = "done" ] && pass "debug.zram.stage=done" || warn "debug.zram.stage is not done"

sh_ tail -c 400 /system/etc/selinux/plat_sepolicy.cil | grep -q 'allow mtk_hal_audio sysfs' \
    && pass "wired-headset SELinux rule present" || fail "wired-headset SELinux rule missing"

pkgs=$(sh_ pm list packages)
for p in com.google.android.gms com.android.vending com.google.android.gsf; do
    printf '%s\n' "$pkgs" | grep -qx "package:$p" && pass "GApps: $p" || fail "GApps missing: $p"
done

removed_apps="org.lineageos.audiofx org.lineageos.jelly com.android.calculator2 org.lineageos.etar com.android.camera2 com.android.deskclock com.android.contacts com.android.dialer com.android.gallery3d org.lineageos.glimpse com.android.messaging org.lineageos.recorder org.lineageos.twelve"
still=""
for p in $removed_apps; do
    printf '%s\n' "$pkgs" | grep -Fqx "package:$p" && still="$still $p"
done
[ -z "$still" ] && pass "all 13 debloated apps absent" || fail "debloated apps still installed:$still"

fw=$(sh_ sha256sum /system/framework/framework.jar | awk '{print $1}')
[ "$fw" = "161769d71d812f3bc0a9a31e0eb80c0c7f4df3068b5a0c69d381fe5124a691e5" ] \
    && pass "YouTube fix: framework.jar patched" || fail "framework.jar sha256 is '$fw', expected the YouTube-fixed image"
fsv=$(sh_ sha256sum /system/framework/framework.jar.fsv_meta | awk '{print $1}')
[ "$fsv" = "531ccaa6a33a47ae39e0c0a2e82a92f64b194331fec9e618f9333365bb3a349b" ] \
    && pass "YouTube fix: framework.jar.fsv_meta matches" || fail "framework.jar.fsv_meta sha256 is '$fsv'"

[ -z "$(sh_ pm path com.android.managedprovisioning)" ] && pass "ManagedProvisioning is absent" || fail "ManagedProvisioning is still installed"
owners=$(sh_ dpm list-owners | grep -vE '^$|[Nn]o (device )?owners?')
[ -z "$owners" ] && pass "no device owner (no MDM)" || fail "device owner present: $owners"
bad=$(printf '%s\n' "$pkgs" | grep -iE 'halo|androidmanagement')
[ -z "$bad" ] && pass "no MDM/Halo packages" || fail "MDM-like packages: $bad"
hosts=$(sh_ cat /system/etc/hosts)
hostsok=1
for h in zero-touch.googleapis.com deviceprovisioning.googleapis.com androidmanagement.googleapis.com; do
    printf '%s\n' "$hosts" | grep -q "$h" || { hostsok=0; fail "hosts missing $h"; }
done
[ "$hostsok" = "1" ] && pass "zero-touch hosts blocked"

sysbta=$(sh_ getprop persist.bluetooth.system_audio_hal.enabled)
[ "$sysbta" != "true" ] && pass "sysbta is off ('$sysbta')" || fail "persist.bluetooth.system_audio_hal.enabled=true"

[ -n "$(sh_ pm path me.phh.ims)" ] && pass "me.phh.ims installed" || fail "me.phh.ims is not installed"
[ -n "$(sh_ ls /system/bin/resetprop_phh)" ] && pass "resetprop_phh present" || fail "resetprop_phh missing"
[ "$(sh_ getprop persist.sys.phh.ims.permanent)" = "1" ] && pass "persist.sys.phh.ims.permanent=1" || warn "persist.sys.phh.ims.permanent is not 1"
[ "$(sh_ getprop persist.dbg.volte_avail_ovr)" = "1" ] && pass "persist.dbg.volte_avail_ovr=1" || warn "persist.dbg.volte_avail_ovr is not 1"

printf '%s\n' "$pkgs" | grep -q '^package:net\.sourceforge\.opencamera$' && pass "Open Camera installed" || warn "Open Camera not installed (install apk/OpenCamera.apk)"

echo
if [ "$FAIL" -gt 0 ]; then
    echo "RESULT: FAIL ($FAIL failure(s), $WARN warning(s))"
    echo "See docs/05-troubleshooting.md."
    exit 1
fi
echo "RESULT: PASS ($WARN warning(s))"
echo "Next: check the headset, camera flash and (with a SIM) a test call by hand, per docs/04-verify.md."
