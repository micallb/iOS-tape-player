#!/usr/bin/env python3
"""Source checks for The Listening Room and After Hours (free rooms with their own
optional type).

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

# The rooms: stable stored names, listed first, named, free.
ROOMS = {"listeningRoom": ("The Listening Room", "Warm walnut · afternoon light", "listening_room", "listeningRoomSizes"),
         "listeningRoomAfterHours": ("After Hours", "Warm walnut · evening lamp", "listening_room_after_hours", "afterHoursSizes")}
curated = re.search(r"static let curated: \[SpindleEnvironment\] = \[(.*?)\]", env, re.S)
order = re.findall(r"\.(\w+)", curated.group(1)) if curated else []
check(order[:2] == ["listeningRoom", "listeningRoomAfterHours"], f"The signature rooms aren't first in curated: {order[:3]}")
item = re.search(r"var studioItem: StudioItem\? \{(.*?)\n    \}", catalog, re.S)
free_line = re.search(r"case ([^\n]*(?:\n\s+\.[^\n]*)*): nil", item.group(1)) if item else None
for case, (name, subtitle, _, _) in ROOMS.items():
    check(re.search(rf"^\s*case {case}\s*$", env, re.M) is not None, f"SpindleEnvironment has no `case {case}`")
    check(f'case .{case}: "{name}"' in env, f"{case}'s name isn't {name!r}")
    check(f'case .{case}: "{subtitle}"' in env, f"{case}'s subtitle isn't {subtitle!r}")
    check(free_line is not None and f".{case}" in free_line.group(1), f"{case} isn't free (studioItem must be nil)")
check(re.search(r"case \.listeningRoom, \.listeningRoomAfterHours: \.listeningRoom\b", env) is not None,
      "Both signature rooms should share RoomAppearance.listeningRoom")

# Defaults: only a brand-new install opens in the signature room; old installs, unknown
# names and the Studio fallback keep the standard room.
# MB retired Analog Studio and Midnight Hi-Fi (1.29.91): the standard room is now the
# Listening Room, and a stored retired room reads as it.
check("static let standard: SpindleEnvironment = .listeningRoom" in env, "SpindleEnvironment.standard isn't The Listening Room")
check("static let retired: Set<SpindleEnvironment> = [.analogStudio, .midnightHiFi]" in env, "The retired rooms aren't listed")
curated_block = re.search(r"static let curated: \[SpindleEnvironment\] = \[(.*?)\]", env, re.S)
check(curated_block is not None and ".analogStudio" not in curated_block.group(1) and ".midnightHiFi" not in curated_block.group(1),
      "A retired room is still offered")
check("SpindleEnvironment.retired.contains(room) ? .standard : room" in settings, "A stored retired room still shows")
check("static let firstLaunch: SpindleEnvironment = .listeningRoom" in env, "New installs don't default to The Listening Room")
check("environment = .firstLaunch" in settings and "isFirstLaunch(d)" in settings and 'd.object(forKey: "cleanByDefault") == nil' in settings,
      "AppSettings doesn't tell a first launch from an old install")
check("SpindleEnvironment(rawValue: stored) ?? .standard" in settings, "An unknown stored room no longer falls back to the standard room")
check("var matchRoomAppearance = true" in settings, "Match room appearance isn't on by default")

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

listening_sizes = re.search(r"static let listeningRoomSizes: \[Shape: CGSize\] = \[(.*?)\]", env, re.S)
sizes_by_name = {"listeningRoomSizes": listening_sizes.group(1) if listening_sizes else None}
check("static let afterHoursSizes: [Shape: CGSize] = listeningRoomSizes" in env, "After Hours' plate sizes aren't declared")
sizes_by_name["afterHoursSizes"] = sizes_by_name["listeningRoomSizes"]
for case, (_, _, plate, sizes_name) in ROOMS.items():
    check(re.search(rf'RoomPlates\(name: "{plate}", sizes: RoomPlates\.{sizes_name}\b', env) is not None,
          f"{case}'s plates aren't named {plate}")
    body = sizes_by_name.get(sizes_name)
    if not body:
        problems.append(f"RoomPlates.{sizes_name} is missing")
        continue
    shapes = re.findall(r"\.(\w+): CGSize\(width: (\d+), height: (\d+)\)", body)
    check({s for s, _, _ in shapes} == {"cover", "portrait", "landscape"}, f"{case} doesn't have cover, portrait and landscape plates")
    for shape, w, h in shapes:
        path = os.path.join(ROOT, "App/Resources/Skin", f"{plate}_{shape}.webp")
        if not os.path.exists(path):
            problems.append(f"Missing plate {os.path.relpath(path, ROOT)}")
            continue
        got = webp_size(path)
        check(got == (int(w), int(h)), f"{os.path.basename(path)} is {got}, the code says {w}×{h}")
        check(os.path.getsize(path) < 600_000, f"{os.path.basename(path)} is over 600 KB")
framing = re.search(r"static let afterHoursFraming: \[Shape: PlateFraming\] = \[(.*?)\]", env, re.S)
check(framing is not None, "After Hours' open-screen framing is missing")
if framing:
    for z in re.findall(r"zoom: ([\d.]+)", framing.group(1)):
        check(1.0 <= float(z) <= 1.28, f"After Hours' plate zoom {z} is outside the bounded 1.0 to 1.28")
check(os.path.exists(os.path.join(ROOT, "App/Resources/Skin/listening_room_stationery.webp")), "The stationery paper is missing")

# The reference pictures stay out of the app.
for base, _, files in os.walk(os.path.join(ROOT, "App")):
    for f in files:
        if (f.startswith(("website-", "approved-", "old-app-", "previous-ui-concept")) or "current-bar-captures" in base
                or "source-masters" in base or f == "typography-reference.html"
                or (f.startswith("listening_room") and f.endswith(".png"))):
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
for lic in ("Libre-Baskerville-OFL.txt", "DM-Sans-OFL.txt", "IBM-Plex-Mono-OFL.txt"):
    check(os.path.exists(os.path.join(ROOT, "App/Resources/Fonts", lic)), f"Missing licence App/Resources/Fonts/{lic}")

# The setting: stored on its own, read back at launch.
check('forKey: "matchRoomAppearance")' in settings and settings.count('"matchRoomAppearance"') >= 3,
      "AppSettings doesn't read and save matchRoomAppearance")

# Just Listen: the tapes' pane is hidden, never torn down (its search and place are kept),
# there's a labelled way back, leaving the app ends it, and it never touches playback.
root = read("App/Sources/Views/RootView.swift")
layout = re.search(r"private struct StudioLayout: View \{(.*?)\n\}\n", root, re.S)
pane = re.search(r"private struct JustListenPane: View \{(.*?)\n\}\n", root, re.S)
check(layout is not None and ".opacity(listening ? 0 : 1)" in layout.group(1) and ".allowsHitTesting(!listening)" in layout.group(1),
      "Just Listen should hide the tapes' pane, not remove it")
check(layout is not None and "p == .background { listening = false }" in layout.group(1), "Just Listen doesn't end when the app leaves")
key = re.search(r"private struct JustListenLeaveKey: View \{(.*?)\n\}\n", root, re.S)
check(pane is not None and "JustListenLeaveKey(" in pane.group(1) and key is not None
      and 'accessibilityLabel("Leave Just Listen")' in key.group(1), "Just Listen has no labelled way back")
for body in filter(None, [layout and layout.group(1), pane and pane.group(1)]):
    for call in ("deck.pressPlay", "deck.insert(", "deck.skip(", "deck.setVolume", "deck.stop"):
        if call in body and "dropDestination" not in body.split(call)[0][-400:]:
            problems.append(f"Just Listen code calls {call}: it must not touch playback")

# The stationery paper: faint (0.10 to 0.22 over parchment), dropped for Increase Contrast
# and Reduce Transparency, and only where a room look is on.
stationery = re.search(r"struct RoomStationery: View \{(.*?)\n\}\n", appearance, re.S)
check(stationery is not None, "RoomStationery is missing")
if stationery:
    ops = [float(o) for o in re.findall(r"\.opacity\(([\d.]+)\)", stationery.group(1))]
    check(bool(ops) and all(0.10 <= o <= 0.22 for o in ops), f"The stationery's opacity {ops} is outside 0.10 to 0.22")
    check("contrast != .increased" in stationery.group(1) and "!reduceTransparency" in stationery.group(1),
          "The stationery doesn't fall back to flat parchment for Increase Contrast and Reduce Transparency")
check(re.search(r"if let room \{\s*content\s*\.scrollContentBackground", appearance) is not None,
      "The paper sheet look must apply only with a room look")
check("preferredColorScheme" not in appearance, "The paper sheet must not change the app's own colour scheme")

# Every exhaustive switch over the letterings names the new one.
for base, _, files in os.walk(os.path.join(ROOT, "App/Sources")):
    for f in files:
        if not f.endswith(".swift"):
            continue
        text = open(os.path.join(base, f), encoding="utf-8").read()
        for m in re.finditer(r"switch (?:style|ink|self) \{(.*?)\n\s*\}", text, re.S):
            body = m.group(1)
            if ".feltTip" in body and ".rubOn" in body and ".listeningRoom" not in body and "default:" not in body:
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
