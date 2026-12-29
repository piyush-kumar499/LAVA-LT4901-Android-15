#!/usr/bin/env bash
# get-image.sh - download, verify and decompress the LT4901 image (macOS/Linux).
#
# Usage:
#   bash scripts/get-image.sh
#
# Result: image/crDroid-11.6-LT4901-hardened-debloated.img
# (debloated + YouTube fix + all earlier hardening fixes)

set -eu

ROOT=$(cd "$(dirname "$0")/.." && pwd)
DEST="$ROOT/image"
mkdir -p "$DEST"

ASSET="crDroid-11.6-LT4901-hardened-debloated.img.xz"
URL="https://github.com/piyush-kumar499/LAVA-LT4901-Android-15/releases/latest/download/$ASSET"
XZ="$DEST/$ASSET"
IMG="$DEST/${ASSET%.xz}"

hash_of() {
    if command -v sha256sum >/dev/null 2>&1; then sha256sum "$1" | awk '{print $1}'
    else shasum -a 256 "$1" | awk '{print $1}'; fi
}

expected_hash() {
    [ -f "$ROOT/CHECKSUMS.sha256" ] || return 0
    awk -v f="$1" '$2 ~ f {print $1; exit}' "$ROOT/CHECKSUMS.sha256"
}

if [ -f "$IMG" ]; then
    echo "  image already exists: $IMG"
else
    if [ ! -f "$XZ" ]; then
        echo "  downloading $ASSET ..."
        if command -v curl >/dev/null 2>&1; then curl -L --fail -o "$XZ" "$URL"
        else wget -O "$XZ" "$URL"; fi
    fi

    exp=$(expected_hash "$ASSET")
    if [ -n "${exp:-}" ]; then
        act=$(hash_of "$XZ")
        if [ "$act" != "$exp" ]; then
            rm -f "$XZ"
            echo "  [FAIL] SHA-256 mismatch for $ASSET (got $act, expected $exp). Deleted; retry." >&2
            exit 1
        fi
        echo "  [OK] download SHA-256 verified"
    else
        echo "  [WARN] no checksum entry found; skipping xz verification"
    fi

    echo "  decompressing..."
    xz -dk "$XZ"
fi

size=$(wc -c < "$IMG" | tr -d ' ')
echo "  image size: $size bytes"
[ "$size" = "3730255872" ] || echo "  [WARN] size differs from the tested 3,730,255,872 bytes"

expimg=$(expected_hash "$(basename "$IMG")")
if [ -n "${expimg:-}" ]; then
    actimg=$(hash_of "$IMG")
    if [ "$actimg" != "$expimg" ]; then
        rm -f "$IMG"
        echo "  [FAIL] SHA-256 mismatch for the decompressed image. Deleted; retry." >&2
        exit 1
    fi
    echo "  [OK] decompressed image SHA-256 verified"
fi

echo
echo "Next: bash scripts/flash.sh \"$IMG\" --yes"
