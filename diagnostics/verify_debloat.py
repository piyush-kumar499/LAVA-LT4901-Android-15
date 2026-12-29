import sys, os, hashlib, importlib, time

OLD = r"image\crDroid-11.6-LT4901-hardened-final.img"
NEW = r"image\crDroid-11.6-LT4901-hardened-debloated.img"
TARGETS = [
    "/system/system_ext/priv-app/AudioFX",
    "/system/product/app/Jelly",
    "/system/product/app/ExactCalculator",
    "/system/product/app/Etar",
    "/system/product/app/Camera2",
    "/system/product/app/DeskClock",
    "/system/product/priv-app/Contacts",
    "/system/product/priv-app/Dialer",
    "/system/product/app/Gallery2",
    "/system/product/app/Glimpse",
    "/system/product/app/messaging",
    "/system/product/app/Recorder",
    "/system/product/app/Twelve",
]
KEEP = [
    "/system/priv-app/me.phh.ims",
    "/system/priv-app/TrebleApp",
    "/system/priv-app/DocumentsUI",
    "/system/priv-app/ContactsProvider",
    "/system/product/priv-app/GmsCore",
    "/system/product/priv-app/ImsServiceEntitlement",
    "/system/product/app/GoogleContactsSyncAdapter",
    "/system/system_ext/priv-app/Launcher3QuickStep",
    "/system/system_ext/priv-app/SetupWizard",
    "/system/system_ext/priv-app/LineageSetupWizard",
]
EXPECT_HOSTS = "822ff96c398a3e51e4bd31d8950564a6d9b9b6381e9125007e2f382cffe560c4"
EXPECT_RC = "d942fab8d2df13af5dc2ffcd34c779675834404695504c5e081fb5bb190152dd"

out = []
def P(s=""):
    out.append(s)
    print(s)

def load(img):
    sys.argv = ["ext4_dump", img]
    if "ext4_dump" in sys.modules:
        return importlib.reload(sys.modules["ext4_dump"])
    sys.path.insert(0, r"diagnostics")
    return importlib.import_module("ext4_dump")

def extents_of(inode):
    try:
        exts, depth = MOD.parse_extents(inode["iblock"])
        return tuple((l, n, p) for (l, n, p) in exts)
    except Exception:
        return None

def snapshot(img):
    global MOD
    MOD = load(img)
    tree = {}
    # iterative walk from root inode 2
    root_ino = 2
    stack = [("", root_ino)]
    while stack:
        prefix, ino = stack.pop()
        inode = MOD.read_inode(ino)
        ents = MOD.list_dir(inode)
        for name, (ci, ft) in ents.items():
            if name in (".", ".."):
                continue
            path = prefix + "/" + name
            ci_ino = MOD.read_inode(ci)
            mode = ci_ino["mode"] & 0xF000
            if mode == 0x4000:
                tree[path] = ("dir", ci, ci_ino["size"], extents_of(ci_ino), None)
                stack.append((path, ci))
            elif mode == 0xA000:
                tree[path] = ("link", ci, ci_ino["size"], None, MOD.readlink(ci_ino))
            else:
                tree[path] = ("file", ci, ci_ino["size"], extents_of(ci_ino), None)
    return tree

t0 = time.time()
P("loading old image tree ...")
A = snapshot(OLD)
P("old paths: %d" % len(A))
P("loading new image tree ...")
B = snapshot(NEW)
P("new paths: %d" % len(B))

def under_target(p):
    return any(p == t or p.startswith(t + "/") for t in TARGETS)

removed = sorted(set(A) - set(B))
added = sorted(set(B) - set(A))
expected_removed = sorted(p for p in A if under_target(p))
P("\nremoved paths: %d (expected %d)" % (len(removed), len(expected_removed)))
P("removed == expected: %s" % (removed == expected_removed))
if removed != expected_removed:
    extra_gone = sorted(set(expected_removed) - set(removed))
    extra_other = sorted(set(removed) - set(expected_removed))
    P("  expected but still present: %s" % extra_gone[:10])
    P("  unexpectedly missing: %s" % extra_other[:10])
P("added paths: %d %s" % (len(added), added[:10]))

# common paths must be untouched: same inode, type, size, extents/link target
bad = []
for p in set(A) & set(B):
    a, b = A[p], B[p]
    if a != b:
        bad.append((p, a[:4], b[:4], a[4], b[4]))
P("common paths checked: %d, modified: %d" % (len(set(A) & set(B)), len(bad)))
for x in bad[:10]:
    P("  MODIFIED: %s old=%s new=%s" % x)

# kept apps present
MOD = load(NEW)
P("\nkeep checks:")
for k in KEEP:
    try:
        ino = MOD.resolve(k)
        P("  PRESENT %s (ino %d)" % (k, ino))
    except Exception as ex:
        P("  MISSING %s (%s)" % (k, type(ex).__name__))
P("target checks:")
for t in TARGETS:
    try:
        ino = MOD.resolve(t)
        P("  STILL PRESENT %s (ino %d)" % (t, ino))
    except Exception:
        P("  gone %s" % t)

# content hashes of protected files
def file_sha(path):
    ino = MOD.resolve(path)
    inode = MOD.read_inode(ino)
    data = MOD.read_file(inode)
    return hashlib.sha256(data).hexdigest(), len(data)

for path, exp in (("/system/etc/hosts", EXPECT_HOSTS), ("/system/etc/init/ims-permanent.rc", EXPECT_RC)):
    h, n = file_sha(path)
    P("  %s size=%d sha256=%s match=%s" % (path, n, h, h == exp))

# raw block diff between the two images (4 KiB blocks)
P("\nraw block diff ...")
BS = 4096
CH = 4 * 1024 * 1024
diff_blocks = 0
changed_ranges = []
diff_first = None
diff_last = None
with open(OLD, "rb") as fa, open(NEW, "rb") as fb:
    off = 0
    while True:
        a = fa.read(CH)
        b = fb.read(CH)
        if not a and not b:
            break
        if len(a) != len(b):
            P("SIZE MISMATCH at %d" % off)
            break
        if a != b:
            for i in range(0, max(len(a), len(b)), BS):
                ba = a[i:i+BS]; bb = b[i:i+BS]
                if ba != bb:
                    diff_blocks += 1
                    boff = off + i
                    if diff_first is None:
                        diff_first = boff
                    diff_last = boff
        off += len(a)
P("differing 4KiB blocks: %d  first=0x%x last=0x%x" % (diff_blocks, diff_first or 0, diff_last or 0))
P("old size=%d new size=%d" % (os.path.getsize(OLD), os.path.getsize(NEW)))
P("done in %.1fs" % (time.time() - t0))

open(r"diagnostics\debloat_verify.txt", "w", encoding="utf-8", newline="\n").write("\n".join(out) + "\n")
