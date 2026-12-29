# get-image.ps1 - download, verify and decompress the LT4901 image (Windows).
#
# Usage:
#   powershell -ExecutionPolicy Bypass -File .\scripts\get-image.ps1
#
# Result: image\crDroid-11.6-LT4901-hardened-debloated.img
# (debloated + YouTube fix + all earlier hardening fixes)

[CmdletBinding()]
param(
    [string]$Destination = ""
)

$ErrorActionPreference = "Stop"
$root = Split-Path -Parent $PSScriptRoot
if (-not $Destination) { $Destination = Join-Path $root "image" }
New-Item -ItemType Directory -Force -Path $Destination | Out-Null

$assetName = "crDroid-11.6-LT4901-hardened-debloated.img.xz"
$url = "https://github.com/piyush-kumar499/LAVA-LT4901-Android-15/releases/latest/download/$assetName"
$xzPath = Join-Path $Destination $assetName
$imgPath = Join-Path $Destination ($assetName -replace '\.xz$', '')

function Get-Checksum([string]$file) { (Get-FileHash -Algorithm SHA256 -Path $file).Hash.ToLower() }

function Expected-Hash([string]$name) {
    $sums = Join-Path $root "CHECKSUMS.sha256"
    if (-not (Test-Path $sums)) { return $null }
    foreach ($line in Get-Content $sums) {
        $parts = $line -split '\s+', 2
        if ($parts.Count -eq 2 -and $parts[1].Trim().TrimStart('*') -eq $name) { return $parts[0].ToLower() }
    }
    return $null
}

function Download-File([string]$uri, [string]$outFile) {
    $curl = Get-Command curl.exe -ErrorAction SilentlyContinue
    if ($curl) {
        & $curl.Source -L --fail --retry 3 -sS -o $outFile $uri
        if ($LASTEXITCODE -eq 0 -and (Test-Path $outFile)) { return }
        if (Test-Path $outFile) { Remove-Item $outFile -Force }
    }
    Invoke-WebRequest -Uri $uri -OutFile $outFile -UseBasicParsing
}

function Expand-Xz([string]$src, [string]$dst) {
    $dir = Split-Path -Parent $dst
    $sevenZip = $null
    if (Get-Command 7z -ErrorAction SilentlyContinue) { $sevenZip = (Get-Command 7z).Source }
    if (-not $sevenZip) {
        $sevenZip = @("$env:ProgramFiles\7-Zip\7z.exe", "${env:ProgramFiles(x86)}\7-Zip\7z.exe") | Where-Object { Test-Path $_ } | Select-Object -First 1
    }
    if ($sevenZip) {
        & $sevenZip x -y -aoa "-o$dir" $src 2>$null | Out-Null
        if (Test-Path $dst) { return }
    }
    if (Get-Command tar -ErrorAction SilentlyContinue) {
        & tar -xf $src -C $dir 2>$null
        if (Test-Path $dst) { return }
    }
    throw "No working xz/7-Zip decompressor found. Install 7-Zip (winget install 7zip.7zip) and retry."
}

if (Test-Path $imgPath) {
    Write-Host "  image already exists: $imgPath"
} else {
    if (-not (Test-Path $xzPath)) {
        Write-Host "  downloading $assetName ..."
        Download-File $url $xzPath
    }
    $expected = Expected-Hash $assetName
    if ($expected) {
        $actual = Get-Checksum $xzPath
        if ($actual -ne $expected) {
            Remove-Item $xzPath -Force
            throw "SHA-256 mismatch for $assetName (got $actual, expected $expected). Deleted; retry the download."
        }
        Write-Host "  [OK] download SHA-256 verified"
    } else {
        Write-Host "  [WARN] no checksum entry found; skipping xz verification"
    }

    Write-Host "  decompressing..."
    Expand-Xz $xzPath $imgPath
}

$size = (Get-Item $imgPath).Length
Write-Host ("  image size: {0} bytes" -f $size)
if ($size -ne 3730255872) { Write-Host "  [WARN] size differs from the tested 3,730,255,872 bytes" }

$expectedImg = Expected-Hash (Split-Path -Leaf $imgPath)
if ($expectedImg) {
    $actualImg = Get-Checksum $imgPath
    if ($actualImg -ne $expectedImg) {
        Remove-Item $imgPath -Force
        throw "SHA-256 mismatch for the decompressed image (got $actualImg, expected $expectedImg). Deleted; retry."
    }
    Write-Host "  [OK] decompressed image SHA-256 verified"
}

Write-Host ""
Write-Host "Next: powershell -ExecutionPolicy Bypass -File .\scripts\flash.ps1 -Image `"$imgPath`" -Yes"
