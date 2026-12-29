# 08 - Debloated "Google-ready" image + YouTube crash fix (current release)

This is the **current release image**. It is built from `crDroid-11.6-LT4901-hardened-final.img` with two sets of changes:

1. The AOSP / LineageOS pre-installed apps below are **deleted from the system image itself**, so they
   do not come back after a factory reset or after flashing this image again.
2. A one-instruction fix in the system `framework.jar` stops the YouTube crash. See
   [09-youtube-fix.md](09-youtube-fix.md) for the full root cause and verification.

Everything else in the image is unchanged (MDM/zero-touch hosts block so Google Play Services cannot
auto-provision/reset the tablet, `ims-permanent.rc` init-crash fix, PHH IMS stack, zRAM, headset
routing, sysbta off, AVB tail neutralised). The image contains every fix, so reflashing is the only
step needed.

It is published on GitHub as release **`v11.6-hardened-debloated`** (marked latest):

| Item | Value |
|---|---|
| Release asset | `crDroid-11.6-LT4901-hardened-debloated.img.xz` |
| Compressed size | 1,160,049,768 bytes |
| Compressed SHA-256 | `ace3d67e19964bbab822ba705b7586ae12f64f906b7604081791e847149c4135` |
| Decompressed file | `image/crDroid-11.6-LT4901-hardened-debloated.img` |
| Decompressed size | 3,730,255,872 bytes |
| Decompressed SHA-256 | `11a66f127a697063fa9f7d81a339bbf5ffbf01e9587460dba64bf2ac24551fd3` |
| Built from | `crDroid-11.6-LT4901-hardened-debloated-pre-ytfix.img` (SHA-256 `aa256cdd9b70855fd4cbf338474ce2723b8e1b2d8888d6a35a176974711d2b98`) |
| Base before debloat | `crDroid-11.6-LT4901-hardened-final.img` (SHA-256 `89433bff17f2a8012a2394aa7ad7d1c137081eb2ebdb3970a8bfee1334f39460`) |
| Flashed partition | `system_b` only (manual fastbootd path, no wipe during the update) |
| Previous public release | `v11.6-hardened`, asset `crDroid-11.6-LT4901-hardened.img.xz` (compressed `d17b00a5e48ce413657dce9e487a376a2719c72f1acfbc0d5e3398522f1192f6`, decompressed `713ff2ca0db1d535656791d43d798b66ca74937f833d019116294a50b7fe80b4`); lacks the debloat and YouTube fix |

`scripts/get-image.ps1`, `scripts/get-image.sh` and `prompts/opencode-flash.md` download this
`-debloated` asset from `/releases/latest/download/`. The older release stays online for rollback;
`CHECKSUMS.sha256` lists both releases.

## Removed from the image (13 folders, 44 files + 43 dirs, ~106.7 MB)

| App | Package | Folder removed from image |
|---|---|---|
| AudioFX | `org.lineageos.audiofx` | `/system/system_ext/priv-app/AudioFX` |
| Browser (Jelly) | `org.lineageos.jelly` | `/system/product/app/Jelly` |
| Calculator (ExactCalculator) | `com.android.calculator2` | `/system/product/app/ExactCalculator` |
| Calendar (Etar) | `org.lineageos.etar` | `/system/product/app/Etar` |
| Camera (Camera2) | `com.android.camera2` | `/system/product/app/Camera2` |
| Clock (DeskClock) | `com.android.deskclock` | `/system/product/app/DeskClock` |
| Contacts (AOSP) | `com.android.contacts` | `/system/product/app/Contacts` |
| Phone (AOSP Dialer) | `com.android.dialer` | `/system/product/priv-app/Dialer` |
| Gallery (Gallery2) | `com.android.gallery3d` | `/system/product/app/Gallery2` |
| Gallery (Glimpse) | `org.lineageos.glimpse` | `/system/product/app/Glimpse` |
| Messaging (AOSP SMS) | `com.android.messaging` | `/system/product/app/messaging` |
| Recorder | `org.lineageos.recorder` | `/system/product/app/Recorder` |
| Music (Twelve) | `org.lineageos.twelve` | `/system/product/app/Twelve` |

Each folder was removed recursively (APK + `oat/` + `lib/`). Google replacements are **not baked
into the image** - install them from the Play Store on the tablet after setup:

- Google Phone (needed for the dialer; until then there is no Phone app - telephony/IMS services stay)
- Google Contacts, Google Messages (set as default SMS app), Chrome, Google Calendar, Google Clock,
  Google Photos, a camera app (Open Camera APK is in `apk/`), and anything else you want.

## YouTube crash fix included

The image also contains the system-side YouTube fix described in [09-youtube-fix.md](09-youtube-fix.md):

- Patched file: `/system/framework/framework.jar` (`classes2.dex`, `MediaMetadata$Builder.scaleBitmap`)
- New `framework.jar` SHA-256: `161769d71d812f3bc0a9a31e0eb80c0c7f4df3068b5a0c69d381fe5124a691e5`
- Regenerated `/system/framework/framework.jar.fsv_meta` SHA-256:
  `531ccaa6a33a47ae39e0c0a2e82a92f64b194331fec9e618f9333365bb3a349b`
- Only 8 4 KiB blocks differ from the pre-YouTube-fix debloated image, all inside those two files.

## Kept on purpose

`me.phh.ims` (PHH IMS / VoLTE - required for calls), `me.phh.treble.app` + overlays,
`com.android.imsserviceentitlement`, MMS service, `ContactsProvider`, `GoogleContactsSyncAdapter`,
`DocumentsUI` (Files / system file picker), `Launcher3QuickStep`, Setup Wizards,
GMS / Play Store / GSF, Lineage settings parts, `org.lineageos.mediatek.incallservice`,
`com.android.providers.calendar` + Google calendar sync adapter, telephony/telecom services.

## How the image was edited

- Ext4 edit with `debugfs` (e2fsprogs 1.47.0): `rm`/`rmdir` on the 13 folders (87 inodes freed),
  run on a copy of the final image; `e2fsck -fn` reports clean:
  `9157/9408 files (0.5% non-contiguous), 861928/896317 blocks` (free blocks 7082 -> 34389,
  free inodes 164 -> 251).
- Only 71 4 KiB blocks differ from the source image for the debloat step: the 13 folders' own
  data/dir/inode blocks, the parent directory entries, block/inode bitmaps, group descriptors and
  superblock counters.
- The YouTube fix then changes only data blocks inside `/system/framework/framework.jar` and
  `/system/framework/framework.jar.fsv_meta` (8 blocks total); ext4 metadata and every other file are
  untouched. `e2fsck -fn` remains clean after the fix.
- Protected files still match their pre-change hashes:
  - `/system/etc/hosts` - `822ff96c398a3e51e4bd31d8950564a6d9b9b6381e9125007e2f382cffe560c4`
  - `/system/etc/init/ims-permanent.rc` - `d942fab8d2df13af5dc2ffcd34c779675834404695504c5e081fb5bb190152dd`
- Tree comparison (old vs new, before YouTube fix): 87 paths removed (exactly the 13 folders and
  their contents), 0 added, 9147 common paths untouched (same inode/type/size/extents/link target).
- The published `.img.xz` is the decompressed `-debloated` image compressed with 7-Zip `xz`
  (LZMA2); `CHECKSUMS.sha256` records both the compressed and decompressed hashes.

## Verification performed on the tablet (LAVA LT4901, slot `_b`)

1. **Debloat build flash:** `system_b` only via fastbootd, no wipe. Booted in 62 s;
   `verify.ps1` -> `PASS (0 warnings)`. All 13 packages absent, kept packages present, `hosts` and
   `ims-permanent.rc` hashes matched, IMS properties set, no crash markers, zero-touch blocked,
   `Device Owner Type: -1`.
2. **Factory reset test (user-approved):** `fastboot -w` + `fastboot format:f2fs metadata`, reboot.
   Fresh Setup Wizard booted; all 13 packages still absent; kept packages present; protected hashes
   and IMS properties intact; `verify.ps1` -> `PASS (1 warning: Open Camera not installed)`.
3. **YouTube fix flash (2026-12-29):** patched `system_b` only via fastbootd, no wipe, 14 sparse
   chunks, 171.6 s; booted in 57 s. On-device hashes for `framework.jar`, `framework.jar.fsv_meta`,
   `hosts` and `ims-permanent.rc` matched; `verify.ps1` -> `PASS (0 warnings)` with all user apps and
   Wi-Fi/setup state preserved.
4. **YouTube playback test after fix:** YouTube `21.51.370` launched on the Big Buck Bunny 4K video
   via VIEW intent. It reached `PlaybackState {state=PLAYING}` with metadata set, started its audio
   track, and ran for over 2 minutes with `logcat -b crash` empty (0 lines) and no FATAL/ANR markers.
   Before the fix, the same app crashed within seconds in
   `MediaMetadata$Builder.scaleBitmap` with `IllegalArgumentException: cannot use a recycled source
   in createBitmap`. YouTube was force-stopped after the test and the screen timeout restored.
5. **Repository verifier updated:** `scripts/verify.ps1` and `scripts/verify.sh` now also check that
   all 13 removed packages are absent and that `framework.jar` / `framework.jar.fsv_meta` match the
   patched SHA-256 hashes. The updated scripts were syntax-checked; the new checks match the
   hashes/packages already verified on the tablet above.

Evidence in the repository: `diagnostics/debloat_paths.txt`, `debloat_debugfs_output.txt`,
`debloat_e2fsck_wsl.txt`, `debloat_dumpe2fs_wsl.txt`, `debloat_verify.txt`,
`flash_debloat_log.txt`, `monitor_30min.log`, and the YouTube fix evidence in
`diagnostics/youtube-fix/` (`patch_build_log.txt`, `image_offline_verify.txt`, `flash_log.txt`,
`verify_after_ytfix.txt`, `youtube_playback_test.txt`, `youtube_playback_logcat.txt`,
`MediaMetadataBuilder.original.dexdump.txt`, `MediaMetadataBuilder.patched.dexdump.txt`). Larger raw
logcats and APK analysis artifacts are kept only in the local development tree.

## Notes

- Apps installed from the Play Store live in `/data`; a future factory reset removes them too and
  they must be reinstalled - that is expected. The removed pre-installed apps stay gone because
  they are no longer in the system image.
- Flashing the older release image (`crDroid-11.6-LT4901-hardened.img` from release
  `v11.6-hardened`) would restore the removed apps and reintroduce the YouTube crash. Always use
  the `-debloated` release asset or `scripts/get-image.ps1` / `scripts/get-image.sh`.
- `docs/03-flash.md` `fastboot -w` + `fastboot format:f2fs metadata` sequence works for resetting
  this image; after reset simply complete Setup Wizard and sign in with Wi-Fi.
