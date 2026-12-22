#!/usr/bin/env python3
"""Source checks for The Listening Room (a free room with its own optional type).

Cheap, no build needed: the room is free and listed, its plates and fonts are in the app
with the sizes and PostScript names the code uses, the reference pictures stay out of
the app, the Match room appearance setting is stored, and the room's colour pairs meet
the contrast they're used at. Exits non-zero with a list of what's wrong.
"""
import os
import re
import struct
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
problems = []


def read(rel):
    with open(os.path.join(ROOT, rel), encoding="utf-8") as f:
        return f.read()


def check(ok, what):
    if not ok:
        problems.append(what)


env = read("App/Sources/Model/SpindleEnvironment.swift")
catalog = read("App/Sources/Studio/StudioCatalog.swift")
appearance = read("App/Sources/Model/RoomAppearance.swift")
settings = read("App/Sources/Model/AppSettings.swift")
project = read("project.yml")

# The room: a stable stored name, listed, named, free.
check(re.search(r"^\s*case listeningRoom\s*$", env, re.M) is not None, "SpindleEnvironment has no `case listeningRoom`")
curated = re.search(r"static let curated: \[SpindleEnvironment\] = \[(.*?)\]", env, re.S)
check(curated is not None and ".listeningRoom" in curated.group(1), "The Listening Room isn't in SpindleEnvironment.curated")
check('case .listeningRoom: "The Listening Room"' in env, "The room's name isn't \"The Listening Room\"")
check('"Warm walnut · afternoon light"' in env, "The room's subtitle is missing")
item = re.search(r"var studioItem: StudioItem\? \{(.*?)\n    \}", catalog, re.S)
check(item is not None and re.search(r"\.listeningRoom[^\n]*: nil", item.group(1)) is not None,
      "The Listening Room isn't free (studioItem must be nil)")

# Its plates: the files the code names, at the sizes it declares.
def webp_size(path):
    with open(path, "rb") as f:
        head = f.read(64)
    if head[:4] != b"RIFF" or head[8:12] != b"WEBP":
        return None
    kind = head[12:16]
    if kind == b"VP8 ":
        w, h = struct.unpack("<HH", head[26:30])
        return w & 0x3FFF, h & 0x3FFF
    if kind == b"VP8L":
        b = head[21:25]
        bits = int.from_bytes(b, "little")
        return (bits & 0x3FFF) + 1, ((bits >> 14) & 0x3FFF) + 1
    if kind == b"VP8X":
        w = int.from_bytes(head[24:27], "little") + 1
        h = int.from_bytes(head[27:30], "little") + 1
        return w, h
    return None

sizes = re.search(r"static let listeningRoomSizes: \[Shape: CGSize\] = \[(.*?)\]", env, re.S)
check(sizes is not None, "RoomPlates.listeningRoomSizes is missing")
check('RoomPlates(name: "listening_room", sizes: RoomPlates.listeningRoomSizes)' in env, "The room's plates aren't named listening_room")
if sizes:
    for shape, w, h in re.findall(r"\.(\w+): CGSize\(width: (\d+), height: (\d+)\)", sizes.group(1)):
        path = os.path.join(ROOT, "App/Resources/Skin", f"listening_room_{shape}.webp")
        if not os.path.exists(path):
            problems.append(f"Missing plate {os.path.relpath(path, ROOT)}")
            continue
        got = webp_size(path)
        check(got == (int(w), int(h)), f"{os.path.basename(path)} is {got}, the code says {w}×{h}")
        check(os.path.getsize(path) < 600_000, f"{os.path.basename(path)} is over 600 KB")

# The reference pictures stay out of the app.
for base, _, files in os.walk(os.path.join(ROOT, "App")):
    for f in files:
        if f.startswith(("website-", "approved-")) or "current-bar-captures" in base or f == "typography-reference.html":
            problems.append(f"Reference file bundled: {os.path.relpath(os.path.join(base, f), ROOT)}")

# The fonts: in the app, registered, and named as the code uses them.
def postscript_name(path):
    data = open(path, "rb").read()
    count = struct.unpack(">H", data[4:6])[0]
    for i in range(count):
        tag, _, off, length = struct.unpack(">4sIII", data[12 + 16 * i:28 + 16 * i])
        if tag != b"name":
            continue
        table = data[off:off + length]
        _, n, strings = struct.unpack(">HHH", table[:6])
        for j in range(n):
            pid, _, _, nid, l, o = struct.unpack(">HHHHHH", table[6 + 12 * j:18 + 12 * j])
            if nid == 6:
                raw = table[strings + o:strings + o + l]
                return raw.decode("utf-16-be") if pid in (0, 3) else raw.decode("latin-1")
    return None

names = dict(re.findall(r"(serif|serifItalic|sans|sansBold|mono): \"([\w-]+)\"", appearance))
for role in ("serif", "serifItalic", "sans", "sansBold", "mono"):
    ps = names.get(role)
    check(ps is not None, f"RoomAppearance.listeningRoom has no {role} font")
    if not ps:
        continue
    path = os.path.join(ROOT, "App/Resources/Fonts", f"{ps}.ttf")
    if not os.path.exists(path):
        problems.append(f"Missing font file App/Resources/Fonts/{ps}.ttf")
        continue
    check(postscript_name(path) == ps, f"{ps}.ttf's PostScript name is {postscript_name(path)!r}")
    check(re.search(rf"^\s*- {re.escape(ps)}\.ttf\s*$", project, re.M) is not None, f"{ps}.ttf isn't in UIAppFonts (project.yml)")
for lic in ("Cormorant-Garamond-OFL.txt", "DM-Sans-OFL.txt", "IBM-Plex-Mono-OFL.txt"):
    check(os.path.exists(os.path.join(ROOT, "App/Resources/Fonts", lic)), f"Missing licence App/Resources/Fonts/{lic}")

# The setting: stored on its own, read back at launch.
check('forKey: "matchRoomAppearance")' in settings and settings.count('"matchRoomAppearance"') >= 3,
      "AppSettings doesn't read and save matchRoomAppearance")

# Every exhaustive switch over the letterings names the new one.
for base, _, files in os.walk(os.path.join(ROOT, "App/Sources")):
    for f in files:
        if not f.endswith(".swift"):
            continue
        text = open(os.path.join(base, f), encoding="utf-8").read()
        for m in re.finditer(r"switch (?:style|ink|self) \{(.*?)\n\s*\}", text, re.S):
            body = m.group(1)
            if ".feltTip" in body and ".labelMaker" in body and ".listeningRoom" not in body and "default:" not in body:
                problems.append(f"{f}: a switch over the letterings leaves out .listeningRoom")

# Contrast of the colour pairs as used (WCAG relative luminance).
hexes = dict(re.findall(r"(\w+): Color\(hex: 0x([0-9A-Fa-f]{6})\)", appearance))

def lum(h):
    def ch(v):
        v /= 255
        return v / 12.92 if v <= 0.03928 else ((v + 0.055) / 1.055) ** 2.4
    r, g, b = (int(h[i:i + 2], 16) for i in (0, 2, 4))
    return 0.2126 * ch(r) + 0.7152 * ch(g) + 0.0722 * ch(b)

def ratio(a, b):
    la, lb = sorted((lum(a), lum(b)), reverse=True)
    return (la + 0.05) / (lb + 0.05)

pairs = [  # (text, background, minimum, where)
    ("ink", "cream", 4.5, "song on the ivory card"),
    ("inkSecondary", "cream", 4.5, "artist on the ivory card"),
    ("olive", "cream", 4.5, "track number on the ivory card"),
    ("sage", "cream", 3.0, "progress line on the ivory card"),
    ("glow", "glass", 4.5, "song behind fluorescent glass"),
    ("glowSecondary", "glass", 4.5, "secondary behind fluorescent glass"),
    ("glowProgress", "glass", 3.0, "progress behind fluorescent glass"),
    ("onDark", "walnut", 4.5, "words on the walnut table"),
    ("onDarkSecondary", "walnut", 4.5, "secondary words on the walnut table"),
    ("onDarkSage", "walnut", 3.0, "sage marks on the walnut table"),
]
for fg, bg, need, where in pairs:
    if fg in hexes and bg in hexes:
        r = ratio(hexes[fg], hexes[bg])
        check(r >= need, f"Contrast {fg} on {bg} ({where}) is {r:.2f}:1, under {need}:1")
    else:
        problems.append(f"Colour {fg} or {bg} missing from RoomAppearance")

if problems:
    print("The Listening Room checks failed:")
    for p in problems:
        print(" -", p)
    sys.exit(1)
print("The Listening Room checks passed.")
