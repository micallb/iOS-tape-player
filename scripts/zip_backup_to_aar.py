#!/usr/bin/env python3
"""Turn a zip-layout .spindlebackup into the Apple Archive layout that the
phone itself writes, so a build that only reads Apple Archive (1.29.75 and
earlier) can restore it.

Apple Archive, as libNeoAppleArchive documents it:
  - each entry is a header "AA01", a little-endian uint16 header size, then
    fields: a 3-letter key and a 1-letter subtype ('1'/'2' uint of that many
    bytes, 'P' uint16 length + string, 'A'/'B'/'C' blob size in 2/4/8 bytes),
    followed by the entry's blob data (DAT);
  - the compressed stream is "pbz" + an algorithm letter, a big-endian uint64
    block size, then per block a big-endian uint64 raw size, a big-endian
    uint64 stored size and the bytes. A block whose stored size equals its raw
    size is kept uncompressed, which is all this script writes.

Usage: python3 scripts/zip_backup_to_aar.py IN.spindlebackup OUT.spindlebackup [--app-version 1.29.75]
"""
import argparse
import json
import struct
import zipfile

BLOCK = 0x400000


def field_uint(key, size, value):
    return key.encode() + str(size).encode() + value.to_bytes(size, "little")


def field_string(key, s):
    b = s.encode()
    return key.encode() + b"P" + struct.pack("<H", len(b)) + b


def field_blob(key, size):
    if size < 0xFFFF:
        return key.encode() + b"A" + struct.pack("<H", size)
    if size < 0xFFFFFFFF:
        return key.encode() + b"B" + struct.pack("<I", size)
    return key.encode() + b"C" + struct.pack("<Q", size)


def entry(kind, path, data=None):
    fields = field_uint("TYP", 1, ord(kind)) + field_string("PAT", path)
    fields += field_uint("MOD", 2, 0o755 if kind == "D" else 0o644)
    if kind == "F":
        fields += field_blob("DAT", len(data))
    header = b"AA01" + struct.pack("<H", 6 + len(fields)) + fields
    return header + (data or b"")


def pbz_stored(raw, magic=b"pbzz"):
    out = bytearray(magic + struct.pack(">Q", BLOCK))
    for i in range(0, len(raw), BLOCK):
        chunk = raw[i:i + BLOCK]
        out += struct.pack(">QQ", len(chunk), len(chunk)) + chunk
    return bytes(out)


def read_back(blob):
    """Parse what we wrote, independently of the writer, as a check."""
    assert blob[:3] == b"pbz", "no pbz magic"
    raw, pos = bytearray(), 12
    while pos < len(blob):
        n, stored = struct.unpack(">QQ", blob[pos:pos + 16])
        assert n == stored and n <= BLOCK
        raw += blob[pos + 16:pos + 16 + n]
        pos += 16 + n
    items, pos = {}, 0
    while pos < len(raw):
        assert raw[pos:pos + 4] == b"AA01", f"bad entry at {pos}"
        hsize = struct.unpack("<H", raw[pos + 4:pos + 6])[0]
        p, end, f, datsize = pos + 6, pos + hsize, {}, 0
        while p < end:
            key, sub = raw[p:p + 3].decode(), chr(raw[p + 3])
            p += 4
            if sub in "12":
                f[key] = int.from_bytes(raw[p:p + int(sub)], "little"); p += int(sub)
            elif sub == "P":
                n = struct.unpack("<H", raw[p:p + 2])[0]
                f[key] = raw[p + 2:p + 2 + n].decode(); p += 2 + n
            elif sub in "ABC":
                w = {"A": 2, "B": 4, "C": 8}[sub]
                datsize = int.from_bytes(raw[p:p + w], "little"); p += w
            else:
                raise AssertionError(f"unknown subtype {sub}")
        assert p == end
        items[f["PAT"]] = (chr(f["TYP"]), bytes(raw[end:end + datsize]))
        pos = end + datsize
    return items


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("src")
    ap.add_argument("out")
    ap.add_argument("--app-version")
    a = ap.parse_args()

    with zipfile.ZipFile(a.src) as z:
        files = {i.filename: z.read(i) for i in z.infolist() if not i.is_dir()}
    if a.app_version and "manifest.json" in files:
        m = json.loads(files["manifest.json"])
        m["appVersion"] = a.app_version
        files["manifest.json"] = json.dumps(m).encode()

    dirs = sorted({n.rsplit("/", 1)[0] for n in files if "/" in n})
    raw = b"".join(entry("D", d) for d in dirs)
    raw += b"".join(entry("F", n, files[n]) for n in sorted(files))
    blob = pbz_stored(raw)

    back = read_back(blob)
    for n, data in files.items():
        assert back[n] == ("F", data), n
    with open(a.out, "wb") as fh:
        fh.write(blob)
    print(f"{a.out}: {len(files)} files in {len(dirs)} folders, {len(blob)} bytes, read back OK")


if __name__ == "__main__":
    main()
