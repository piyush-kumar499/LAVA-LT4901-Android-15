#!/usr/bin/env python3
"""Patch Android 15 framework.jar MediaMetadata$Builder.scaleBitmap so it stops
recycling the caller-owned Bitmap, and update the matching .fsv_meta sidecar.

Run inside the temporary e2fsprogs WSL distro against a copy of the debloated image.
All edits are in-place, same-size block writes; ext4 metadata is not touched.
"""
import hashlib
import os
import shutil
import struct
import subprocess
import sys
import zipfile
import zlib

BS = 4096
JAR_PATH = "/system/framework/framework.jar"
FSV_PATH = "/system/framework/framework.jar.fsv_meta"
EXPECTED_JAR_SIZE = 42166005
EXPECTED_FSV_SIZE = 339968
EXPECTED_ORIGINAL_JAR_SHA256 = "b9bee7d366bbe305beef0f9de28349d56373e648b10b6b66116db7ae18381e22"

# MediaMetadata$Builder.scaleBitmap() bytecode in classes2.dex:
#   0039: invoke-virtual {v5}, Landroid/graphics/Bitmap;.recycle:()V   (scaled bitmap: keep)
#   003c: invoke-virtual {v4}, Landroid/graphics/Bitmap;.recycle:()V   (caller bitmap: BUG -> replace with nops)
#   003f: return-object v0
DEX_METHOD_OFFSET = 0x446480
BUGGY_INSN = bytes.fromhex("6e1045010400")
NOP_INSN = bytes.fromhex("000000000000")


def run(cmd):
    p = subprocess.run(cmd, stdout=subprocess.PIPE, stderr=subprocess.PIPE)
    if p.returncode != 0:
        raise RuntimeError("command failed %r: %s %s" % (cmd, p.stdout.decode(errors="replace"), p.stderr.decode(errors="replace")))
    return p.stdout.decode(errors="replace")


def debugfs_blocks(img, path):
    out = run(["debugfs", "-R", "blocks %s" % path, img])
    return [int(x) for x in out.split()]


def debugfs_dump(img, path, local):
    run(["debugfs", "-R", "dump %s %s" % (path, local), img])
    return open(local, "rb").read()


def build_fsv(data):
    blocks = [data[i:i + BS].ljust(BS, b"\0") for i in range(0, len(data), BS)]
    levels = [[hashlib.sha256(b).digest() for b in blocks]]
    while len(levels[-1]) > 1:
        cur = levels[-1]
        pad = (-len(cur)) % 128
        if pad:
            cur = cur + [b"\0" * 32] * pad
        levels.append([hashlib.sha256(b"".join(cur[i:i + 128])).digest() for i in range(0, len(cur), 128)])
    root = levels[-1][0]
    hdr = bytearray(BS)
    struct.pack_into("<I", hdr, 0, 1)
    struct.pack_into("<BBBBI", hdr, 4, 1, 1, 12, 0, 0)  # version, sha256, log2(blocksize), salt_size, sig_size
    struct.pack_into("<Q", hdr, 12, len(data))
    hdr[20:52] = root
    tree = bytearray()
    for lv in reversed(levels[:-1]):
        chunk = b"".join(lv)
        chunk += b"\0" * ((-len(chunk)) % BS)
        tree += chunk
    return bytes(hdr) + bytes(tree), root, levels


def patch_jar(jar_in, jar_out):
    orig = open(jar_in, "rb").read()
    assert len(orig) == EXPECTED_JAR_SIZE, len(orig)
    assert hashlib.sha256(orig).hexdigest() == EXPECTED_ORIGINAL_JAR_SHA256
    data = bytearray(orig)

    with zipfile.ZipFile(jar_in) as z:
        info = z.getinfo("classes2.dex")
        assert info.compress_type == 0, "classes2.dex must be STORED"
        lh = info.header_offset
        old_entries = {i.filename: hashlib.sha256(z.read(i.filename)).hexdigest() for i in z.infolist()}
    sig, ver, flag, comp, mt, md, crc, csize, usize, nlen, elen = struct.unpack_from("<IHHHHHIIIHH", data, lh)
    assert sig == 0x04034B50 and comp == 0 and flag == 0
    name = bytes(data[lh + 30:lh + 30 + nlen])
    assert name == b"classes2.dex", name
    dstart = lh + 30 + nlen + elen
    assert csize == usize
    dex = bytearray(data[dstart:dstart + usize])
    assert dex[:8] == b"dex\n039\x00"
    old_checksum, = struct.unpack_from("<I", dex, 8)
    old_sha = bytes(dex[12:32])
    assert zlib.adler32(dex[12:]) & 0xFFFFFFFF == old_checksum
    assert hashlib.sha1(dex[32:]).digest() == old_sha

    # Confirm exact target site and surrounding instructions.
    assert dex[DEX_METHOD_OFFSET - 6:DEX_METHOD_OFFSET] == bytes.fromhex("6e1045010500"), "scaled-bitmap recycle not found before target"
    assert dex[DEX_METHOD_OFFSET:DEX_METHOD_OFFSET + 6] == BUGGY_INSN, "caller-bitmap recycle not found at target"
    assert dex[DEX_METHOD_OFFSET + 6:DEX_METHOD_OFFSET + 8] == bytes.fromhex("1100"), "return-object not found after target"
    print("target dex bytes before:", dex[DEX_METHOD_OFFSET - 6:DEX_METHOD_OFFSET + 8].hex(" "))

    # Patch: remove only `invoke-virtual {v4}, Bitmap.recycle()` (both registers 4 and 5).
    dex[DEX_METHOD_OFFSET:DEX_METHOD_OFFSET + 6] = NOP_INSN
    new_sha = hashlib.sha1(dex[32:]).digest()
    dex[12:32] = new_sha
    new_checksum = zlib.adler32(dex[12:]) & 0xFFFFFFFF
    struct.pack_into("<I", dex, 8, new_checksum)
    data[dstart:dstart + usize] = dex

    # Update ZIP CRC in local header and central directory for classes2.dex.
    new_crc = zlib.crc32(dex) & 0xFFFFFFFF
    struct.pack_into("<I", data, lh + 14, new_crc)
    eocd = data.rfind(b"PK\x05\x06")
    assert eocd >= 0 and eocd + 22 == len(data)
    cd_size, cd_off = struct.unpack_from("<II", data, eocd + 12)
    pos = cd_off
    found = False
    while pos < cd_off + cd_size:
        assert data[pos:pos + 4] == b"PK\x01\x02"
        nlen_c, elen_c, clen_c = struct.unpack_from("<HHH", data, pos + 28)
        cname = bytes(data[pos + 46:pos + 46 + nlen_c])
        if cname == b"classes2.dex":
            struct.pack_into("<I", data, pos + 16, new_crc)
            found = True
        pos += 46 + nlen_c + elen_c + clen_c
    assert found and pos == eocd

    out = bytes(data)
    assert len(out) == len(orig)
    open(jar_out, "wb").write(out)
    print("classes2.dex: lh=%d data_start=%d crc=%08x -> %08x" % (lh, dstart, crc, new_crc))
    print("classes2.dex: adler32=%08x -> %08x" % (old_checksum, new_checksum))
    print("classes2.dex: sha1=%s -> %s" % (old_sha.hex(), new_sha.hex()))
    print("patched dex bytes after: ", dex[DEX_METHOD_OFFSET - 6:DEX_METHOD_OFFSET + 8].hex(" "))

    # Verify zip integrity and every other entry unchanged.
    assert zipfile.ZipFile(jar_out).testzip() is None
    with zipfile.ZipFile(jar_out) as z:
        new_entries = {i.filename: hashlib.sha256(z.read(i.filename)).hexdigest() for i in z.infolist()}
        patched_dex = z.read("classes2.dex")
    assert list(old_entries) == list(new_entries)
    changed = [n for n in old_entries if old_entries[n] != new_entries[n]]
    assert changed == ["classes2.dex"], changed
    assert hashlib.sha256(patched_dex).hexdigest() != old_entries["classes2.dex"]
    assert hashlib.sha256(out).hexdigest()
    print("patched jar size:", len(out), "sha256:", hashlib.sha256(out).hexdigest())
    print("zip test: OK; changed entries only:", changed)
    return out


def write_blocks(img, blocks, data, expected_blocks):
    assert len(blocks) == expected_blocks, (len(blocks), expected_blocks)
    assert len(data) <= expected_blocks * BS
    with open(img, "r+b") as f:
        for idx, blk in enumerate(blocks):
            chunk = data[idx * BS:(idx + 1) * BS]
            if not chunk:
                break
            f.seek(blk * BS)
            f.write(chunk)
        f.flush()
        os.fsync(f.fileno())


def main():
    img = sys.argv[1]
    work = "/root/ytfix_work"
    shutil.rmtree(work, ignore_errors=True)
    os.makedirs(work)

    jar_in = os.path.join(work, "framework.orig.jar")
    fsv_in = os.path.join(work, "framework.orig.jar.fsv_meta")
    jar_out = os.path.join(work, "framework.patched.jar")
    fsv_out = os.path.join(work, "framework.patched.jar.fsv_meta")

    print("=== dump originals from image ===")
    orig_jar = debugfs_dump(img, JAR_PATH, jar_in)
    orig_fsv = debugfs_dump(img, FSV_PATH, fsv_in)
    assert len(orig_jar) == EXPECTED_JAR_SIZE
    assert len(orig_fsv) == EXPECTED_FSV_SIZE
    assert hashlib.sha256(orig_jar).hexdigest() == EXPECTED_ORIGINAL_JAR_SHA256
    print("framework.jar:", len(orig_jar), hashlib.sha256(orig_jar).hexdigest())
    print("framework.jar.fsv_meta:", len(orig_fsv), hashlib.sha256(orig_fsv).hexdigest())

    print("=== verify fsv_meta generator against stock sidecar ===")
    rebuilt_orig_fsv, orig_root, orig_levels = build_fsv(orig_jar)
    assert rebuilt_orig_fsv == orig_fsv, "fsv_meta generator does not match stock file"
    print("stock fsv_meta rebuilt byte-for-byte: OK; levels", [len(l) for l in orig_levels], "root", orig_root.hex())

    print("=== patch framework.jar ===")
    patched_jar = patch_jar(jar_in, jar_out)

    print("=== rebuild fsv_meta for patched jar ===")
    patched_fsv, patched_root, patched_levels = build_fsv(patched_jar)
    assert len(patched_fsv) == len(orig_fsv) == EXPECTED_FSV_SIZE
    open(fsv_out, "wb").write(patched_fsv)
    print("patched fsv_meta:", len(patched_fsv), hashlib.sha256(patched_fsv).hexdigest())
    print("root hash:", orig_root.hex(), "->", patched_root.hex())

    print("=== map blocks in image ===")
    jar_blocks = debugfs_blocks(img, JAR_PATH)
    fsv_blocks = debugfs_blocks(img, FSV_PATH)
    jar_expected = (EXPECTED_JAR_SIZE + BS - 1) // BS
    fsv_expected = EXPECTED_FSV_SIZE // BS
    assert len(jar_blocks) == jar_expected, (len(jar_blocks), jar_expected)
    assert len(fsv_blocks) == fsv_expected, (len(fsv_blocks), fsv_expected)
    print("framework.jar blocks:", len(jar_blocks), "first", jar_blocks[0], "last", jar_blocks[-1], "contiguous", jar_blocks == list(range(jar_blocks[0], jar_blocks[0] + len(jar_blocks))))
    print("fsv_meta blocks:", len(fsv_blocks), "first", fsv_blocks[0], "last", fsv_blocks[-1], "contiguous", fsv_blocks == list(range(fsv_blocks[0], fsv_blocks[0] + len(fsv_blocks))))

    print("=== write patched files into image blocks (same size; metadata untouched) ===")
    write_blocks(img, jar_blocks, patched_jar, jar_expected)
    write_blocks(img, fsv_blocks, patched_fsv, fsv_expected)
    run(["sync"])

    print("=== re-dump from patched image and verify ===")
    dump_jar = os.path.join(work, "framework.redump.jar")
    dump_fsv = os.path.join(work, "framework.redump.jar.fsv_meta")
    redump_jar = debugfs_dump(img, JAR_PATH, dump_jar)
    redump_fsv = debugfs_dump(img, FSV_PATH, dump_fsv)
    assert redump_jar == patched_jar
    assert redump_fsv == patched_fsv
    assert zipfile.ZipFile(dump_jar).testzip() is None
    # Verify rebuilt fsv_meta from the jar read back out of the image.
    check_fsv, check_root, _ = build_fsv(redump_jar)
    assert check_fsv == redump_fsv and check_root == patched_root
    print("redumped framework.jar sha256:", hashlib.sha256(redump_jar).hexdigest())
    print("redumped fsv_meta sha256:", hashlib.sha256(redump_fsv).hexdigest())
    print("ALL IN-IMAGE CHECKS PASSED")


if __name__ == "__main__":
    main()
