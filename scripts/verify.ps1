# verify.ps1 - verify a LAVA LT4901 running the hardened crDroid 11.6 image.
#
# Usage:
#   powershell -ExecutionPolicy Bypass -File .\scripts\verify.ps1
#   powershell -ExecutionPolicy Bypass -File .\scripts\verify.ps1 -TimeoutSec 0
#   powershell -ExecutionPolicy Bypass -File .\scripts\verify.ps1 -Serial <serial>
#
# Exit code 0 = PASS, 1 = at least one check failed.

[CmdletBinding()]
param(
    [string]$Adb = "",
    [int]$TimeoutSec = 300,
    [string]$Serial = ""
)

$ErrorActionPreference = "Continue"
$script:fail = 0
$script:warn = 0

function Say([string]$t) { Write-Host $t }
function Pass([string]$t) { Write-Host ("  [PASS] " + $t) -ForegroundColor Green }
function Warn([string]$t) { Write-Host ("  [WARN] " + $t) -ForegroundColor Yellow; $script:warn++ }
function Fail([string]$t) { Write-Host ("  [FAIL] " + $t) -ForegroundColor Red; $script:fail++ }

function Resolve-Tool([string]$Explicit, [string]$Name) {
    if ($Explicit) {
        if (Test-Path $Explicit) { return (Resolve-Path $Explicit).Path }
        throw "Specified $Name path does not exist: $Explicit"
    }
    $candidates = @()
    if ($env:LOCALAPPDATA) { $candidates += (Join-Path $env:LOCALAPPDATA "Android\Sdk\platform-tools\$Name.exe") }
    $candidates += "C:\platform-tools\$Name.exe"
    if ($env:ProgramFiles) { $candidates += (Join-Path $env:ProgramFiles "platform-tools\$Name.exe") }
    foreach ($c in $candidates) { if (Test-Path $c) { return (Resolve-Path $c).Path } }
    $cmd = Get-Command $Name -ErrorAction SilentlyContinue
    if ($cmd) { return $cmd.Source }
    return $null
}

function Sh([string]$Command) {
    $output = & $script:adbPath shell $Command 2>&1
    return ((($output | ForEach-Object { "$_" }) -join "`n") -replace "`r", "")
}

Say "=== LAVA LT4901 : crDroid 11.6 hardened verification ==="
$script:adbPath = Resolve-Tool $Adb "adb"
if (-not $script:adbPath) { Write-Host "  [FAIL] adb not found." -ForegroundColor Red; exit 1 }
Say ("  adb: " + $script:adbPath)
if ($Serial) { $env:ANDROID_SERIAL = $Serial; Say ("  device: " + $Serial) }

# --- wait for boot -------------------------------------------------------
if ($TimeoutSec -gt 0) {
    Say "  waiting for Android (up to $TimeoutSec s)..."
    $deadline = (Get-Date).AddSeconds($TimeoutSec)
    $booted = $false
    while ((Get-Date) -lt $deadline) {
        $devices = (& $script:adbPath devices 2>&1 | ForEach-Object { "$_" }) -join "`n"
        if ($devices -match "(?m)^\S+\s+device\s*$") {
            if ((Sh "getprop sys.boot_completed").Trim() -eq "1") { $booted = $true; break }
        }
        Start-Sleep -Seconds 5
    }
    if (-not $booted) {
        Fail "Android did not report sys.boot_completed=1 within $TimeoutSec s"
        Say ""; Say "RESULT: FAIL ($($script:fail) failure(s), $($script:warn) warning(s))"; exit 1
    }
}

$devices = (& $script:adbPath devices 2>&1 | ForEach-Object { "$_" }) -join "`n"
$ready = @(); foreach ($l in ($devices -split "`n")) { if ($l -match '^(\S+)\s+device\s*$') { $ready += $Matches[1] } }
if ($ready.Count -eq 0) { Fail "no adb device (unauthorized or disconnected)"; Say ""; Say "RESULT: FAIL"; exit 1 }
if (-not $Serial -and $ready.Count -gt 1) { Fail ("multiple adb devices; pass -Serial <serial>"); Say ""; Say "RESULT: FAIL"; exit 1 }
Pass "adb device connected"

# --- identity ------------------------------------------------------------
$model    = (Sh "getprop ro.product.device").Trim()
$hw       = (Sh "getprop ro.hardware").Trim()
$sdk      = (Sh "getprop ro.build.version.sdk").Trim()
$release  = (Sh "getprop ro.build.version.release").Trim()
$crdroid  = (Sh "getprop ro.crdroid.build.version").Trim()
$bootType = (Sh "getprop ro.build.type").Trim()
$debug    = (Sh "getprop ro.debuggable").Trim()
$enforce  = (Sh "getenforce").Trim()

if ($model -eq "LT4901") { Pass "model is LT4901" } else { Fail "model is '$model', expected LT4901" }
if ($hw -eq "mt8786") { Pass "hardware is mt8786" } else { Warn "hardware is '$hw', expected mt8786" }
if ($sdk -eq "35") { Pass "Android SDK is 35 (Android 15)" } else { Warn "Android SDK is '$sdk', expected 35" }
if ($release -eq "15") { Pass "Android release is 15" } else { Warn "release is '$release', expected 15" }
if ($crdroid -eq "11.6") { Pass "crDroid build is 11.6" } else { Warn "crDroid build is '$crdroid', expected 11.6" }
if ($bootType -eq "user") { Pass "ro.build.type=user" } else { Warn "ro.build.type='$bootType'" }
if ($debug -eq "0") { Pass "ro.debuggable=0 (no root by design)" } else { Warn "ro.debuggable='$debug'" }
if ($enforce -eq "Enforcing") { Pass "SELinux is Enforcing" } else { Fail "SELinux is '$enforce', expected Enforcing" }

# --- boot / mounts -------------------------------------------------------
if ((Sh "getprop sys.boot_completed").Trim() -eq "1") { Pass "sys.boot_completed=1" } else { Fail "sys.boot_completed is not 1" }
$slot = (Sh "getprop ro.boot.slot_suffix").Trim()
if ($slot -eq "_a" -or $slot -eq "_b") { Pass "boot slot $slot" } else { Warn "slot suffix '$slot'" }

$mounts = Sh "mount"
$metaLine = @($mounts -split "`n" | Where-Object { $_ -match "\s+on\s+/metadata\s+type\s+" }) -join ""
if (-not $metaLine) {
    Fail "/metadata is not mounted"
} elseif ($metaLine -match "\s+on\s+/metadata\s+type\s+tmpfs") {
    Fail "/metadata is tmpfs - boot-loop fix is NOT active"
} elseif ($metaLine -match "\s+on\s+/metadata\s+type\s+f2fs") {
    Pass "/metadata is f2fs"
} else {
    Warn ("/metadata mounted but unexpected: " + $metaLine)
}
$dataLine = @($mounts -split "`n" | Where-Object { $_ -match "\s+on\s+/data\s+type\s+" }) -join ""
if ($dataLine -match "\s+on\s+/data\s+type\s+f2fs") { Pass "/data is f2fs" } else { Warn "/data is not f2fs" }

# --- zram (4 GB) ---------------------------------------------------------
$meminfo = Sh "cat /proc/meminfo"
$swap = ""
if ($meminfo -match "SwapTotal:\s*(\d+)\s*kB") { $swap = $Matches[1] }
if ($swap -and [int64]$swap -gt 4000000) {
    Pass ("zRAM SwapTotal is $swap kB (~4 GB)")
} elseif ($swap) {
    Fail ("zRAM SwapTotal is $swap kB, expected about 4194300 kB")
} else {
    Fail "could not read SwapTotal"
}
$zHook = (Sh "getprop debug.zram.hook").Trim()
$zStage = (Sh "getprop debug.zram.stage").Trim()
if ($zHook -eq "1") { Pass "debug.zram.hook=1" } else { Fail "debug.zram.hook is '$zHook', expected 1" }
if ($zStage -eq "done") { Pass "debug.zram.stage=done" } else { Warn "debug.zram.stage is '$zStage'" }

# --- wired headset patch ------------------------------------------------
$cil = Sh "tail -c 400 /system/etc/selinux/plat_sepolicy.cil"
if ($cil -match "allow mtk_hal_audio sysfs") { Pass "wired-headset SELinux rule present" } else { Fail "wired-headset SELinux rule missing" }

# --- GApps ---------------------------------------------------------------
$pkgs = Sh "pm list packages"
foreach ($p in @("com.google.android.gms", "com.android.vending", "com.google.android.gsf")) {
    if ($pkgs -match ("package:" + [regex]::Escape($p) + "\b")) { Pass "GApps: $p" } else { Fail "GApps missing: $p" }
}

# --- debloated apps removed ---------------------------------------------
$removedApps = @(
    "org.lineageos.audiofx", "org.lineageos.jelly", "com.android.calculator2",
    "org.lineageos.etar", "com.android.camera2", "com.android.deskclock",
    "com.android.contacts", "com.android.dialer", "com.android.gallery3d",
    "org.lineageos.glimpse", "com.android.messaging", "org.lineageos.recorder",
    "org.lineageos.twelve"
)
$stillPresent = @()
foreach ($p in $removedApps) {
    if ($pkgs -match ("package:" + [regex]::Escape($p) + "\b")) { $stillPresent += $p }
}
if ($stillPresent.Count -eq 0) {
    Pass "all 13 debloated apps absent"
} else {
    Fail ("debloated apps still installed: " + ($stillPresent -join ", "))
}

# --- YouTube crash fix (patched framework.jar) ---------------------------
$fwHash = (Sh "sha256sum /system/framework/framework.jar").Trim()
if ($fwHash.StartsWith("161769d71d812f3bc0a9a31e0eb80c0c7f4df3068b5a0c69d381fe5124a691e5")) {
    Pass "YouTube fix: framework.jar patched"
} else {
    Fail ("framework.jar sha256 is not the YouTube-fixed image: " + $fwHash)
}
$fsvHash = (Sh "sha256sum /system/framework/framework.jar.fsv_meta").Trim()
if ($fsvHash.StartsWith("531ccaa6a33a47ae39e0c0a2e82a92f64b194331fec9e618f9333365bb3a349b")) {
    Pass "YouTube fix: framework.jar.fsv_meta matches"
} else {
    Fail ("framework.jar.fsv_meta sha256 mismatch: " + $fsvHash)
}

# --- MDM / zero-touch ----------------------------------------------------
$mp = (Sh "pm path com.android.managedprovisioning").Trim()
if (-not $mp) { Pass "ManagedProvisioning is absent" } else { Fail "ManagedProvisioning is still installed" }
$ownersRaw = Sh "dpm list-owners"
$owners = @($ownersRaw -split "`n" | Where-Object { $_.Trim() -ne "" -and $_ -notmatch "(?i)^no (device )?owners?" })
if ($owners.Count -eq 0) { Pass "no device owner (no MDM)" } else { Fail ("device owner present: " + ($owners -join "; ")) }
$bad = @($pkgs -split "`n" | Where-Object { $_ -match "(?i)halo|androidmanagement" })
if ($bad.Count -eq 0) { Pass "no MDM/Halo packages" } else { Fail ("MDM-like packages: " + ($bad -join "; ")) }
$hosts = Sh "cat /system/etc/hosts"
$hostsOk = $true
foreach ($h in @("zero-touch.googleapis.com", "deviceprovisioning.googleapis.com", "androidmanagement.googleapis.com")) {
    if ($hosts -notmatch [regex]::Escape($h)) { $hostsOk = $false; Fail "hosts missing $h" }
}
if ($hostsOk) { Pass "zero-touch hosts blocked" }

# --- sysbta off ----------------------------------------------------------
$sysbta = (Sh "getprop persist.bluetooth.system_audio_hal.enabled").Trim()
if ($sysbta -ne "true") { Pass "sysbta is off ('$sysbta')" } else { Fail "persist.bluetooth.system_audio_hal.enabled=true" }

# --- IMS stack -----------------------------------------------------------
$imsApk = (Sh "pm path me.phh.ims").Trim()
if ($imsApk) { Pass "me.phh.ims installed" } else { Fail "me.phh.ims is not installed" }
$resetprop = Sh "ls -l /system/bin/resetprop_phh"
if ($resetprop -match "resetprop_phh") { Pass "resetprop_phh present" } else { Fail "resetprop_phh missing" }
$imsPermanent = (Sh "getprop persist.sys.phh.ims.permanent").Trim()
if ($imsPermanent -eq "1") { Pass "persist.sys.phh.ims.permanent=1" } else { Warn "persist.sys.phh.ims.permanent is '$imsPermanent'" }
$volte = (Sh "getprop persist.dbg.volte_avail_ovr").Trim()
if ($volte -eq "1") { Pass "persist.dbg.volte_avail_ovr=1" } else { Warn "persist.dbg.volte_avail_ovr is '$volte'" }

# --- Open Camera ---------------------------------------------------------
if ($pkgs -match "package:net\.sourceforge\.opencamera\b") { Pass "Open Camera installed" } else { Warn "Open Camera not installed (install apk/OpenCamera.apk)" }

# --- summary -------------------------------------------------------------
Say ""
if ($script:fail -gt 0) {
    Say "RESULT: FAIL ($($script:fail) failure(s), $($script:warn) warning(s))"
    Say "See docs/05-troubleshooting.md."
    exit 1
}
Say "RESULT: PASS ($($script:warn) warning(s))"
Say "Next: check the headset, camera flash and (with a SIM) a test call by hand, per docs/04-verify.md."
exit 0
