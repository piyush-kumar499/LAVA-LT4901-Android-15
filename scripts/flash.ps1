# flash.ps1 - flash the hardened crDroid 11.6 (Android 15) image to a LAVA LT4901.
#
# Usage:
#   powershell -ExecutionPolicy Bypass -File .\scripts\flash.ps1 -Image .\image\crDroid-11.6-LT4901-hardened-debloated.img -Yes
#
# Options:
#   -Image <path>   image file to flash (required)
#   -Serial <s>     target a specific device when more than one is connected
#   -Yes            skip the interactive wipe confirmation
#   -SkipCamera     do not install Open Camera after boot
#   -Adb / -Fastboot  explicit tool paths
#
# WARNING: this ALWAYS erases all user data. The script only ever writes
# system_<current-slot>. It never touches boot, vendor, vbmeta, preloader,
# super, dtbo, or the inactive slot.

[CmdletBinding()]
param(
    [Parameter(Mandatory = $true)]
    [string]$Image,

    [switch]$Yes,
    [switch]$SkipCamera,
    [string]$Serial = "",
    [string]$Adb = "",
    [string]$Fastboot = ""
)

$ErrorActionPreference = "Continue"

# The tested image is exactly this size; the system partition is resized to it.
$ExpectedSize = 3730255872

function Say([string]$text) { Write-Host $text }
function Step([string]$text) { Write-Host ""; Write-Host ("=== " + $text + " ===") -ForegroundColor Cyan }
function Ok([string]$text) { Write-Host ("  [OK] " + $text) -ForegroundColor Green }
function Warn([string]$text) { Write-Host ("  [WARN] " + $text) -ForegroundColor Yellow }
function Die([string]$text) { Write-Host ("  [FAIL] " + $text) -ForegroundColor Red; exit 1 }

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

function Invoke-Native {
    param([string]$Exe, [string[]]$Arguments, [switch]$AllowFail)
    $output = & $Exe @Arguments 2>&1
    $code = $LASTEXITCODE
    $text = (($output | ForEach-Object { "$_" }) -join "`n")
    if ($code -ne 0 -and -not $AllowFail) {
        throw ("$Exe " + ($Arguments -join " ") + " failed (exit $code):`n" + $text)
    }
    return [pscustomobject]@{ Code = $code; Text = $text }
}

function Wait-Fastboot([string]$Exe, [int]$Seconds = 120) {
    $deadline = (Get-Date).AddSeconds($Seconds)
    while ((Get-Date) -lt $deadline) {
        $r = Invoke-Native -Exe $Exe -Arguments @("devices") -AllowFail
        if ($r.Text -match ("(?m)^" + [regex]::Escape($script:targetSerial) + "\s+fastboot\s*$")) { return $true }
        Start-Sleep -Seconds 2
    }
    return $false
}

function Wait-Android([string]$Exe, [int]$Seconds = 600) {
    $deadline = (Get-Date).AddSeconds($Seconds)
    while ((Get-Date) -lt $deadline) {
        $devices = (Invoke-Native -Exe $Exe -Arguments @("devices") -AllowFail).Text
        if ($devices -match ("(?m)^" + [regex]::Escape($script:targetSerial) + "\s+device\s*$")) {
            $boot = ((Invoke-Native -Exe $Exe -Arguments @("shell", "getprop", "sys.boot_completed") -AllowFail).Text).Trim()
            if ($boot -eq "1") { return $true }
        }
        Start-Sleep -Seconds 5
    }
    return $false
}

# --- resolve tools and image --------------------------------------------
$adbPath = Resolve-Tool $Adb "adb"
$fbPath = Resolve-Tool $Fastboot "fastboot"
if (-not $adbPath) { Die "adb not found. Install platform-tools or pass -Adb." }
if (-not $fbPath) { Die "fastboot not found. Install platform-tools or pass -Fastboot." }

if (-not (Test-Path $Image)) { Die "image not found: $Image" }
$imageItem = Get-Item $Image
$imagePath = $imageItem.FullName
$imageSize = $imageItem.Length

Say "=== LAVA LT4901 : crDroid 11.6 hardened flash ==="
Say ("  adb:      " + $adbPath)
Say ("  fastboot: " + $fbPath)
Say ("  image:    " + $imagePath)
Say ("  size:     " + $imageSize + " bytes")

if ($imageSize -ne $ExpectedSize) {
    Warn ("image size is not the tested $ExpectedSize bytes; make sure this is the LT4901 image")
} else {
    Ok "image size matches the tested release"
}

# --- confirmation -------------------------------------------------------
Say ""
Say "This will ERASE ALL DATA on the tablet (photos, chats, apps)." -ForegroundColor Yellow
Say "The bootloader must already be unlocked."
if (-not $Yes) {
    $answer = Read-Host "Type WIPE to continue"
    if ($answer -ne "WIPE") { Die "aborted by user" }
}

# --- pick the target device ---------------------------------------------
Step "1/8 device and fastbootd"
$adbList = (Invoke-Native -Exe $adbPath -Arguments @("devices") -AllowFail).Text
$fbList = (Invoke-Native -Exe $fbPath -Arguments @("devices") -AllowFail).Text
$adbSerials = @(); foreach ($l in ($adbList -split "`n")) { if ($l -match '^(\S+)\s+device\s*$') { $adbSerials += $Matches[1] } }
$fbSerials = @(); foreach ($l in ($fbList -split "`n")) { if ($l -match '^(\S+)\s+fastboot\s*$') { $fbSerials += $Matches[1] } }
$allSerials = @(@($adbSerials + $fbSerials) | Select-Object -Unique)

if ($Serial) {
    if ($allSerials -notcontains $Serial) {
        Die ("serial '" + $Serial + "' is not connected (adb: " + ($adbSerials -join ", ") + "; fastboot: " + ($fbSerials -join ", ") + ")")
    }
    $script:targetSerial = $Serial
} elseif ($allSerials.Count -eq 1) {
    $script:targetSerial = $allSerials[0]
} elseif ($allSerials.Count -eq 0) {
    Die "no adb or fastboot device. Unlock the tablet, use a data cable, accept the 'Allow USB debugging' prompt, then retry."
} else {
    Die ("multiple devices connected (" + ($allSerials -join ", ") + "). Disconnect the others or pass -Serial <serial>.")
}
$env:ANDROID_SERIAL = $script:targetSerial
Ok ("target device: " + $script:targetSerial)

if ($adbSerials -contains $script:targetSerial) {
    $model = ((Invoke-Native -Exe $adbPath -Arguments @("shell", "getprop", "ro.product.device") -AllowFail).Text).Trim()
    if ($model -ne "LT4901") { Die "device model is '$model', expected LT4901. Refusing to flash." }
    Ok "device model is LT4901"

    $battery = 100
    $batText = ((Invoke-Native -Exe $adbPath -Arguments @("shell", "dumpsys", "battery") -AllowFail).Text)
    if ($batText -match "level:\s*(\d+)") { $battery = [int]$Matches[1] }
    if ($battery -lt 50) { Die "battery is $battery%; charge to at least 50% and retry." }
    Ok "battery is $battery%"

    Say "  rebooting to fastbootd..."
    Invoke-Native -Exe $adbPath -Arguments @("reboot", "fastboot") -AllowFail | Out-Null
    if (-not (Wait-Fastboot $fbPath 120)) {
        Die "fastbootd did not appear. Reconnect USB, run 'adb reboot fastboot', and retry."
    }
    Ok "fastbootd is up"
} elseif ($fbSerials -contains $script:targetSerial) {
    Ok "device already in fastboot/fastbootd"
} else {
    Die "device vanished before flashing. Reconnect it and retry."
}

$isUserspace = (Invoke-Native -Exe $fbPath -Arguments @("getvar", "is-userspace") -AllowFail).Text
if ($isUserspace -match "is-userspace:\s*no") {
    Say "  in bootloader; switching to fastbootd..."
    Invoke-Native -Exe $fbPath -Arguments @("reboot", "fastboot") -AllowFail | Out-Null
    if (-not (Wait-Fastboot $fbPath 120)) { Die "could not enter fastbootd from the bootloader" }
    Ok "fastbootd is up"
}

# --- slot / unlock / size ------------------------------------------------
Step "2/8 slot, unlock state, partition size"
$slotOut = (Invoke-Native -Exe $fbPath -Arguments @("getvar", "current-slot") -AllowFail).Text
if ($slotOut -match "current-slot:\s*([ab])") { $currentSlot = $Matches[1] } else { Die "could not read current-slot:`n$slotOut" }
Ok "current slot: $currentSlot"

$unlockOut = (Invoke-Native -Exe $fbPath -Arguments @("getvar", "unlocked") -AllowFail).Text
if ($unlockOut -match "unlocked:\s*yes") {
    Ok "bootloader is unlocked"
} elseif ($unlockOut -match "unlocked:\s*no") {
    Die "bootloader is locked. Unlock it first (docs/02-unlock-bootloader.md)."
} else {
    Warn "could not confirm unlock state:`n$unlockOut"
}

$partName = "system_$currentSlot"
$sizeOut = (Invoke-Native -Exe $fbPath -Arguments @("getvar", "partition-size:$partName") -AllowFail).Text
$partSize = 0
if ($sizeOut -match "partition-size:$partName`:\s*(0x[0-9a-fA-F]+|\d+)") {
    $rawSize = $Matches[1]
    if ($rawSize -match "^0x") { $partSize = [Convert]::ToInt64($rawSize.Substring(2), 16) } else { $partSize = [Convert]::ToInt64($rawSize) }
}
if ($partSize -lt $imageSize) {
    Say ("  $partName is $partSize bytes; resizing to $imageSize")
    $resize = Invoke-Native -Exe $fbPath -Arguments @("resize-logical-partition", $partName, "$imageSize") -AllowFail
    if ($resize.Code -ne 0) { Die ("resize failed; the super partition may be full.`n" + $resize.Text) }
    Ok "resized $partName"
} else {
    Ok "partition is large enough ($partSize bytes)"
}

# --- flash ---------------------------------------------------------------
Step "3/8 flash $partName"
Say "  this takes about 2-4 minutes for a 3.7 GB image..."
$flash = Invoke-Native -Exe $fbPath -Arguments @("flash", $partName, $imagePath) -AllowFail
if ($flash.Code -ne 0) {
    Write-Host $flash.Text
    Die "flash failed. Do not flash boot/vbmeta/vendor. Recheck the image and partition size, then retry once."
}
Ok "flashed $partName"

# --- wipe ----------------------------------------------------------------
Step "4/8 erase user data"
$wipeResult = Invoke-Native -Exe $fbPath -Arguments @("-w") -AllowFail
Write-Host $wipeResult.Text
if ($wipeResult.Code -ne 0) { Die "fastboot -w failed; do not boot the tablet as-is." }
Ok "user data erased"

Step "5/8 format metadata as f2fs"
$metaResult = Invoke-Native -Exe $fbPath -Arguments @("format:f2fs", "metadata") -AllowFail
Write-Host $metaResult.Text
if ($metaResult.Code -ne 0) { Warn "metadata format failed; the image may still format it on first boot" } else { Ok "metadata formatted as f2fs" }

# --- reboot and wait -----------------------------------------------------
Step "6/8 reboot"
$reboot = Invoke-Native -Exe $fbPath -Arguments @("reboot") -AllowFail
if ($reboot.Code -ne 0) { Die ("reboot failed:`n" + $reboot.Text) }
Ok "reboot sent"

Step "7/8 wait for Android"
Say "  first boot can take 2-10 minutes; do not power off..."
if (-not (Wait-Android $adbPath 900)) {
    Die "Android did not report sys.boot_completed=1 within 15 minutes. Run 'adb logcat -d' and see docs/05-troubleshooting.md."
}
Ok "Android booted"

# --- Open Camera ---------------------------------------------------------
Step "8/8 Open Camera"
if ($SkipCamera) {
    Warn "skipped (-SkipCamera)"
} else {
    $apk = Join-Path (Split-Path -Parent $PSScriptRoot) "apk\OpenCamera.apk"
    if (-not (Test-Path $apk)) { $apk = Join-Path (Split-Path -Parent $PSScriptRoot) "apk\net.sourceforge.opencamera.apk" }
    if (Test-Path $apk) {
        $inst = Invoke-Native -Exe $adbPath -Arguments @("install", "-r", $apk) -AllowFail
        Write-Host $inst.Text
        if ($inst.Text -match "Success") {
            Ok "Open Camera installed"
            Invoke-Native -Exe $adbPath -Arguments @("shell", "pm", "grant", "net.sourceforge.opencamera", "android.permission.CAMERA") -AllowFail | Out-Null
            Invoke-Native -Exe $adbPath -Arguments @("shell", "pm", "grant", "net.sourceforge.opencamera", "android.permission.RECORD_AUDIO") -AllowFail | Out-Null
            Ok "camera permissions granted"
        } else {
            Warn "Open Camera install failed; install it later from apk/OpenCamera.apk"
        }
    } else {
        Warn "apk/OpenCamera.apk not found; install it later from the repository"
    }
}

Say ""
Say "Done. Next: powershell -ExecutionPolicy Bypass -File .\scripts\verify.ps1"
exit 0
