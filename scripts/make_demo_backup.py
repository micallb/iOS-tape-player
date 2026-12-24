#!/usr/bin/env python3
"""Make a Spindle demo backup: made-up mixtapes (no real artists, songs or album art)
that all play the three original demo songs bundled with the app. For marketing
screenshots and quick testing. Restore it in Settings › Your tapes.

The tapes come from scripts/demo_backup_mixtapes.json: the 14 of the old screenshot mode
(MarketingSeed), four dressed in the Spindle Studio families, and the Demo Tape.

Output is a .spindlebackup in the zip layout (manifest.json, library.json, Music/,
Artwork/). Spindle 1.29.76 and later read zip backups as well as Apple Archive ones;
for older builds, scripts/zip_backup_to_aar.py rewrites it as an Apple Archive.
No defaults.plist: restoring it leaves the listener's settings as they are.

Usage: python3 scripts/make_demo_backup.py OUT.spindlebackup
       python3 scripts/make_demo_backup.py --no-music App/Resources/DemoTapes.zip   (the copy built into the app)
Needs Pillow for the cover art.
"""
import datetime
import io
import json
import math
import os
import random
import subprocess
import sys
import uuid
import re
import zipfile

from PIL import Image, ImageDraw

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")
DEMO = [("demo_a1_static_bloom", "Static Bloom"), ("demo_a2_window_seat", "Window Seat"),
        ("demo_b1_night_drive", "Night Drive")]
APPLE_EPOCH = datetime.datetime(2001, 1, 1, tzinfo=datetime.timezone.utc)
rng = random.Random(1986)


def uid():
    return str(uuid.UUID(int=rng.getrandbits(128), version=4)).upper()


def apple_time(dt):
    return (dt - APPLE_EPOCH).total_seconds()


def length(path):
    out = subprocess.run(["ffprobe", "-v", "quiet", "-show_entries", "format=duration", "-of", "csv=p=0", path],
                         capture_output=True, text=True).stdout.strip()
    return float(out) if out else 40.0


# ---------- cover art: the eight Studio cover designs, drawn as CoverDesign draws them
# in the app (App/Sources/Studio/CoverDesigns.swift), so every demo cover can be made
# there too (Tape editor › Cover) ----------

def hexc(v):
    return ((v >> 16) & 255, (v >> 8) & 255, v & 255)


def vgrad(img, colors, y0, y1):
    d = ImageDraw.Draw(img)
    w = img.width
    n = len(colors) - 1
    for y in range(int(y0), int(y1)):
        t = (y - y0) / max(1, (y1 - y0)) * n
        i = min(n - 1, int(t))
        f = t - i
        a, b = hexc(colors[i]), hexc(colors[i + 1])
        d.line([(0, y), (w, y)], fill=tuple(int(a[k] + (b[k] - a[k]) * f) for k in range(3)))


def art(kind, side=800):
    img = Image.new("RGB", (side, side))
    d = ImageDraw.Draw(img)
    S = side
    if kind == "grid":
        vgrad(img, [0x120428, 0x3a0b5c, 0xff3f8e], 0, S * 0.62)
        sun = Image.new("RGB", (S, S))
        vgrad(sun, [0xffe14d, 0xff6a3d, 0xff2d7a], S * 0.14, S * 0.62)
        mask = Image.new("L", (S, S))
        ImageDraw.Draw(mask).ellipse([S * .25, S * .14, S * .75, S * .64], fill=255)
        img.paste(sun, (0, 0), mask)
        for k in range(6):
            y = S * (0.42 + k * 0.035)
            d.rectangle([0, y, S, y + 4 + k * 2.4], fill=hexc(0x3a0b5c))
        d.rectangle([0, S * .62, S, S], fill=hexc(0x0b0220))
        for k in range(9):
            t = k / 8
            d.line([(S * .5, S * .62), (S * (-0.8 + 2.6 * t), S)], fill=hexc(0x2ef2ff), width=3)
        for k in range(7):
            y = S * .62 + S * .38 * ((k + 1) / 7) ** 1.8
            d.line([(0, y), (S, y)], fill=hexc(0x2ef2ff), width=3)
    elif kind == "sunset":
        vgrad(img, [0x1f1147, 0xc2416b, 0xf6a34a, 0xfde3a0], 0, S)
        d.ellipse([S * .32, S * .44, S * .68, S * .8], fill=hexc(0xfff4d6))
        d.rectangle([0, S * .68, S, S], fill=hexc(0x2a1640))
        for k in range(5):
            y = S * (0.72 + k * 0.05)
            d.rectangle([S * (0.3 + k * .03), y, S * (0.3 + k * .03) + S * (0.4 - k * .06), y + 6], fill=hexc(0xf6a34a))
    elif kind == "rings":
        d.rectangle([0, 0, S, S], fill=hexc(0xf7d6e0))
        cols = [0xe63973, 0xf28ab2, 0xfbe3a1, 0x7a2e8c, 0xf7d6e0]
        for k in range(10):
            r = S * (0.62 - k * 0.06)
            d.ellipse([S / 2 - r, S / 2 - r, S / 2 + r, S / 2 + r], fill=hexc(cols[k % 5]))
    elif kind == "bands":
        cols = [0x0b1d3a, 0x143d6b, 0x1f6f8b, 0x3fb6a8, 0x9be3c3, 0xf2f7d9]
        for k, c in enumerate(cols):
            d.rectangle([0, S * k / 6, S, S * (k + 1) / 6 + 1], fill=hexc(c))
        d.ellipse([S * .62, S * .12, S * .78, S * .28], fill=hexc(0xf2f7d9))
    elif kind == "dots":
        d.rectangle([0, 0, S, S], fill=hexc(0xfff3e2))
        cols = [0xff5a5f, 0x00b3a6, 0xffb400, 0x6c5ce7, 0xff8ac6]
        r2 = random.Random(7)
        for k in range(38):
            r = S * (0.03 + 0.09 * r2.random())
            x, y = S * r2.random(), S * r2.random()
            d.ellipse([x - r, y - r, x + r, y + r], fill=hexc(cols[k % 5]))
    elif kind == "waves":
        vgrad(img, [0x8fe3f0, 0x1d8fb8, 0x0b3557], 0, S)
        for k in range(7):
            base = S * (0.3 + k * 0.1)
            pts = [(x, base + 22 * math.sin(x / S * math.pi * 4 + k)) for x in range(0, S + 8, 8)]
            layer = Image.new("RGBA", (S, S))
            ImageDraw.Draw(layer).polygon(pts + [(S, S), (0, S)], fill=(255, 255, 255, int(255 * (0.08 + k * 0.02))))
            img.paste(layer, (0, 0), layer)
    elif kind == "bloom":
        d.rectangle([0, 0, S, S], fill=hexc(0x16302b))
        petals = [0xf2a7c3, 0xf7cf6b, 0xb8e0c2, 0xf28c6b]
        for i, (px, py) in enumerate([(.3, .35), (.7, .3), (.5, .68), (.18, .78), (.84, .74)]):
            cx, cy, r = S * px, S * py, S * (0.17 if i == 2 else 0.11)
            for k in range(8):
                a = k / 8 * 2 * math.pi
                x, y = cx + math.cos(a) * r * .7 - r * .45, cy + math.sin(a) * r * .7 - r * .45
                d.ellipse([x, y, x + r * .9, y + r * .9], fill=hexc(petals[i % 4]))
            d.ellipse([cx - r * .32, cy - r * .32, cx + r * .32, cy + r * .32], fill=hexc(0xfff2c2))
    elif kind == "checker":
        d.rectangle([0, 0, S, S], fill=hexc(0x14101f))
        n = 10
        cell = S / n
        import colorsys
        for y in range(n):
            for x in range(n):
                if (x + y) % 2 == 0:
                    t = y / n
                    r, g, b = colorsys.hsv_to_rgb((0.78 + 0.2 * t) % 1, 0.7, 0.35 + 0.5 * (1 - t))
                    d.rectangle([x * cell, y * cell, (x + 1) * cell, (y + 1) * cell], fill=(int(r * 255), int(g * 255), int(b * 255)))
        ball = Image.new("RGB", (S, S))
        vgrad(ball, [0xffffff, 0xb7b7c9, 0x5c5c78], S * .22, S * .66)
        bd = ImageDraw.Draw(ball)
        for k in range(12):
            v = S * (0.22 + k * 0.04)
            bd.line([(0, v), (S, v)], fill=(70, 70, 90), width=2)
            bd.line([(v + S * .06, 0), (v + S * .06, S)], fill=(70, 70, 90), width=2)
        mask = Image.new("L", (S, S))
        ImageDraw.Draw(mask).ellipse([S * .28, S * .22, S * .72, S * .66], fill=255)
        img.paste(ball, (0, 0), mask)
    buf = io.BytesIO()
    img.save(buf, "JPEG", quality=86)
    return buf.getvalue()


# ---------- tapes ----------

def track(title, artist, seconds, file):
    return {"id": uid(), "title": title, "artist": artist, "duration": float(seconds), "fileName": file}


def tape(m, now, i, files, cover):
    n = [0]

    def ref(t):
        f = files[n[0] % len(files)]
        n[0] += 1
        return track(t[0], t[1], t[2], f)
    t = {
        "id": uid(), "title": m["title"], "artist": m["artist"], "source": "files",
        "sideA": [ref(x) for x in m["a"]], "sideB": [ref(x) for x in m["b"]],
        "minutesPerSide": float(m["minutes"]), "shell": m["shell"], "label": m["label"],
        "tapeType": "metal", "ink": m["ink"],
        "created": apple_time(now - datetime.timedelta(days=3 * i)),
        "originalChecked": True,
        "wound": m["minutes"] * 60 * m["wound"], "faceUp": "a", "reversed": False,
    }
    if cover:
        t["artworkFile"] = cover
    if m.get("jcard"):
        t["jcard"] = m["jcard"]
    return t


def swift_raw_values(path, enum):
    """The JSON strings a Swift `enum X: String` decodes: the case name, or its = "raw"."""
    text = open(os.path.join(ROOT, path), encoding="utf-8").read()
    body = re.search(r"enum %s: String[^{]*\{(.*?)\n\}" % enum, text, re.S).group(1)
    raws = set()
    for line in body.splitlines():
        # Case declarations only (four spaces in), not the `case .x:` of a switch.
        if not re.match(r"    case [a-zA-Z]", line):
            continue
        line = line.split("//")[0].strip()
        for part in line[5:].split(","):
            name, _, raw = part.partition("=")
            raws.add(raw.strip().strip('"') if raw else name.strip())
    return raws


def check_library(tapes, loose):
    """Fail here, not on the phone: mirror what TapeLibrary.isLibrary decodes (Tape and
    TrackRef are synthesized Codable, so every non-optional key is required, defaults or
    not, and each enum takes only its raw values)."""
    model = "App/Sources/Model/Tape.swift"
    enums = {
        "source": swift_raw_values(model, "TapeSource"),
        "shell": swift_raw_values(model, "ShellStyle"),
        "label": swift_raw_values(model, "LabelStyle"),
        "tapeType": swift_raw_values(model, "TapeType"),
        "faceUp": swift_raw_values(model, "Side"),
        "jcard": swift_raw_values("App/Sources/Studio/StudioCassettes.swift", "StudioFamily"),
    }
    required = ["id", "title", "artist", "source", "sideA", "sideB", "minutesPerSide", "shell", "label",
                "tapeType", "ink", "created", "wound", "faceUp", "reversed"]
    problems = []

    def track_ok(where, t):
        for k, kind in (("id", str), ("title", str), ("artist", str), ("duration", (int, float))):
            if not isinstance(t.get(k), kind):
                problems.append(f"{where}: {k} missing or wrong type")
        if "fileName" in t and not isinstance(t["fileName"], str):
            problems.append(f"{where}: fileName not a string")

    for i, t in enumerate(tapes):
        where = f"tape {i} ({t.get('title')})"
        problems += [f"{where}: no {k}" for k in required if k not in t]
        for k, allowed in enums.items():
            if k in t and t[k] is not None and t[k] not in allowed:
                problems.append(f"{where}: {k} {t[k]!r} isn't one of {sorted(allowed)}")
        for k in ("minutesPerSide", "created", "wound"):
            if k in t and not isinstance(t[k], (int, float)):
                problems.append(f"{where}: {k} must be a number")
        for side in ("sideA", "sideB"):
            for j, tr in enumerate(t.get(side, [])):
                track_ok(f"{where} {side}[{j}]", tr)
    for j, tr in enumerate(loose):
        track_ok(f"looseTracks[{j}]", tr)
    if problems:
        sys.exit("library.json wouldn't load in Spindle:\n  " + "\n  ".join(problems))


def main(out, with_music=True):
    data = json.load(open(os.path.join(ROOT, "scripts", "demo_backup_mixtapes.json"), encoding="utf-8"))
    now = datetime.datetime(2026, 12, 20, 12, 0, tzinfo=datetime.timezone.utc)
    files = [f + ".m4a" for f, _ in DEMO]
    music = {f + ".m4a": os.path.join(ROOT, "App", "Resources", "Demo", f + ".m4a") for f, _ in DEMO}
    artwork, tapes = {}, []
    for i, m in enumerate(data["studio"] + data["mixtapes"]):
        cover = None
        if m.get("art"):
            cover = f"demo_cover_{i}.jpg"
            artwork[cover] = art(m["art"])
        tapes.append(tape(m, now, i, files, cover))
    # The Demo Tape, as the app installs it, at the back of the shelf.
    loose = [track(title, "Spindle", length(music[f + ".m4a"]), f + ".m4a") for f, title in DEMO]
    longest = max(loose[0]["duration"] + loose[1]["duration"], loose[2]["duration"])
    tapes.append({
        "id": uid(), "title": "Demo Tape", "artist": "Spindle House Band", "source": "files",
        "sideA": loose[:2], "sideB": loose[2:], "minutesPerSide": math.ceil((longest + 6) / 6) / 10,
        "shell": "clear", "label": "stripes", "tapeType": "metal", "ink": "labelMaker",
        "created": apple_time(now - datetime.timedelta(days=60)), "originalChecked": True,
        "wound": 0.0, "faceUp": "a", "reversed": False,
    })
    manifest = {"format": 1, "created": now.strftime("%Y-%m-%dT%H:%M:%SZ"), "appVersion": "1.29.76",
                "tapes": len(tapes)}
    check_library(tapes, loose)
    with zipfile.ZipFile(out, "w", zipfile.ZIP_DEFLATED) as z:
        z.writestr("manifest.json", json.dumps(manifest))
        z.writestr("library.json", json.dumps({"tapes": tapes, "looseTracks": loose}, ensure_ascii=False))
        # The app's own copy leaves the songs out: they are already in the app
        # (App/Resources/Demo) and Settings › Developer › Load demo tapes adds them.
        for name, path in (music.items() if with_music else []):
            z.write(path, "Music/" + name, compress_type=zipfile.ZIP_STORED)
        for name, blob in artwork.items():
            z.writestr("Artwork/" + name, blob, compress_type=zipfile.ZIP_STORED)
    print(f"{out}: {len(tapes)} tapes, {len(artwork)} covers, {os.path.getsize(out)} bytes")


if __name__ == "__main__":
    args = [a for a in sys.argv[1:] if a != "--no-music"]
    main(args[0] if args else "Spindle Demo Tapes.spindlebackup", with_music="--no-music" not in sys.argv)
