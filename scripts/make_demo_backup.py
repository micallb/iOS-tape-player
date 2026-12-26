#!/usr/bin/env python3
"""Make a Spindle demo backup: made-up mixtapes (no real artists, songs or album art)
that all play the three original demo songs bundled with the app. For marketing
screenshots and quick testing. Restore it in Settings › Your tapes.

The tapes come from scripts/demo_backup_mixtapes.json: the 14 of the old screenshot mode
(MarketingSeed), four dressed in the Spindle Studio families, and the Demo Tape. How each
is dressed (every Studio option, a different way on each tape) is in scripts/demo_looks.py.

Output is a .spindlebackup in the zip layout (manifest.json, library.json, Music/,
Artwork/). Spindle 1.29.76 and later read zip backups as well as Apple Archive ones;
for older builds, scripts/zip_backup_to_aar.py rewrites it as an Apple Archive.
No defaults.plist: restoring it leaves the listener's settings as they are.

Usage: python3 scripts/make_demo_backup.py OUT.spindlebackup
       (--no-music leaves the songs out)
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

from demo_looks import LOOKS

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
# there too (Tape editor › Cover). The other eleven are pictures of our own, as a listener's
# own picture would be ----------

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
    else:
        img = picture(kind, side)
    buf = io.BytesIO()
    img.save(buf, "JPEG", quality=88)
    return buf.getvalue()


def picture(kind, side):
    """The covers that aren't Studio designs: flat posters, drawn at twice the size."""
    S = side * 2
    img = Image.new("RGB", (S, S))
    d = ImageDraw.Draw(img)

    def box(x0, y0, x1, y1, c, r=0):
        d.rounded_rectangle([S * x0, S * y0, S * x1, S * y1], S * r, fill=hexc(c))

    def dot(x, y, r, c):
        d.ellipse([S * (x - r), S * (y - r), S * (x + r), S * (y + r)], fill=hexc(c))

    def poly(c, *pts):
        d.polygon([(S * x, S * y) for x, y in pts], fill=hexc(c))

    def line(c, w, *pts):
        d.line([(S * x, S * y) for x, y in pts], fill=hexc(c), width=int(S * w), joint="curve")

    r2 = random.Random(kind)
    if kind == "files":
        box(0, 0, 1, 1, 0xB5573B)
        for k, c in enumerate([0xEEE5D0, 0xE3B98F, 0xF6EFDF, 0xD99A6C, 0xEEE5D0]):
            y = 0.2 + k * 0.14
            box(0.14 + (k % 3) * 0.24, y - 0.055, 0.36 + (k % 3) * 0.24, y + 0.05, c, 0.015)
            box(0.08, y, 0.92, 1.05, c, 0.02)
            line(0x33353A, 0.003, (0.14, y + 0.05), (0.86, y + 0.05))
        line(0x8E3B24, 0.005, (0.14, 0.86), (0.6, 0.86))
    elif kind == "plot":
        box(0, 0, 1, 1, 0xE9E5DB)
        for k in range(1, 20):
            w = 0.0035 if k % 5 == 0 else 0.0015
            line(0xB9C4C6, w, (k / 20, 0), (k / 20, 1))
            line(0xB9C4C6, w, (0, k / 20), (1, k / 20))
        for k, c in enumerate([0xF6B79B, 0xF28A62, 0xE2502A]):
            pts = [(x / 40, 0.42 + k * 0.17 + (0.11 - k * 0.02) * math.sin(x / 40 * 7 + k * 1.7)) for x in range(41)]
            poly(c, *pts, (1, 1), (0, 1))
        line(0x2A2B2D, 0.007, (0.12, 0.62), (0.34, 0.3), (0.6, 0.44), (0.86, 0.16))
        for x, y in [(0.12, 0.62), (0.34, 0.3), (0.6, 0.44), (0.86, 0.16)]:
            dot(x, y, 0.022, 0x2A2B2D)
            dot(x, y, 0.011, 0xE9E5DB)
    elif kind == "forest":
        vgrad(img, [0x0F2A20, 0x2C5B45, 0xC3A45B], 0, S)
        dot(0.68, 0.3, 0.13, 0xF2E4B8)
        for row, (c, base, h) in enumerate([(0x3E6E55, 0.72, 0.3), (0x254D3A, 0.86, 0.38), (0x12291F, 1.02, 0.46)]):
            for k in range(9 - row):
                x = (k + 0.3 * r2.random()) / (8 - row)
                hh = h * (0.7 + 0.4 * r2.random())
                for t in range(4):
                    top, w = base - hh + t * hh * 0.2, hh * (0.1 + t * 0.07)
                    poly(c, (x, top), (x - w, top + hh * 0.34), (x + w, top + hh * 0.34))
                box(0, base - 0.02, 1, 1, c)
    elif kind == "lanes":
        box(0, 0, 1, 1, 0x1C2F57)
        for k, c in enumerate([0x3E78C8, 0x8FB6EE, 0xF2F6FB, 0x1F7F7A, 0x57C7BD]):
            x = -0.25 + k * 0.25
            poly(c, (x, 1), (x + 0.13, 1), (x + 0.73, 0), (x + 0.6, 0))
        for k in range(5):
            t = 0.08 + k * 0.2
            poly(0xFFC83D, (0.36 + t * 0.6, 1 - t), (0.385 + t * 0.6, 1 - t), (0.385 + (t + 0.1) * 0.6, 0.9 - t), (0.36 + (t + 0.1) * 0.6, 0.9 - t))
    elif kind == "pool":
        box(0, 0, 1, 1, 0x37C3D6)
        for k in range(9):
            pts = [(x / 40, 0.05 + k * 0.12 + 0.018 * math.sin(x / 40 * 18 + k * 2)) for x in range(41)]
            line(0x9BEAF0, 0.008, *pts)
        poly(0xF7E3BF, (0, 0), (0.42, 0), (0, 0.42))
        for k in range(8):
            d.pieslice([S * 0.33, S * 0.3, S * 0.87, S * 0.84], k * 45, k * 45 + 45, fill=hexc([0xFF5A4A, 0xFFF6E3][k % 2]))
        dot(0.6, 0.57, 0.12, 0x37C3D6)
        for k in range(5):
            d.pieslice([S * -0.16, S * -0.16, S * 0.16, S * 0.16], k * 18, k * 18 + 10, fill=hexc(0xFFB52E))
    elif kind == "kitchen":
        box(0, 0, 1, 1, 0xF6D9A8)
        for x in range(8):
            for y in range(5):
                if (x + y) % 2:
                    box(x / 8, y / 8, (x + 1) / 8, (y + 1) / 8, 0xF0C684)
        box(0, 0.74, 1, 1, 0x7A3E1D)
        box(0.12, 0.36, 0.62, 0.74, 0xC8451F, 0.04)
        dot(0.27, 0.55, 0.105, 0x3A1D10)
        for k in range(5):
            line(0xF6D9A8, 0.006, (0.19, 0.49 + k * 0.03), (0.35, 0.49 + k * 0.03))
        box(0.42, 0.43, 0.58, 0.5, 0xFFF3DC, 0.01)
        line(0xC8451F, 0.006, (0.52, 0.43), (0.52, 0.5))
        dot(0.46, 0.62, 0.032, 0xFFF3DC)
        dot(0.55, 0.62, 0.032, 0xFFF3DC)
        line(0x3A1D10, 0.008, (0.56, 0.36), (0.72, 0.12))
        dot(0.885, 0.65, 0.055, 0xFFFDF6)
        dot(0.885, 0.65, 0.03, 0x7A3E1D)
        box(0.7, 0.56, 0.88, 0.74, 0xFFFDF6, 0.03)
        for k in range(2):
            line(0xFFFDF6, 0.01, *[(0.755 + k * 0.07 + 0.015 * math.sin(t), 0.52 - t * 0.025) for t in range(7)])
    elif kind == "road":
        vgrad(img, [0x2B3F8F, 0xF0835A, 0xFFD25E], 0, S * 0.55)
        dot(0.5, 0.5, 0.14, 0xFFF2C2)
        poly(0x5B3A6B, (0, 0.55), (0, 0.42), (0.2, 0.3), (0.38, 0.55))
        poly(0x472B5C, (1, 0.55), (1, 0.36), (0.8, 0.27), (0.6, 0.55))
        box(0, 0.55, 1, 1, 0xC9743C)
        poly(0x2A2433, (0.47, 0.55), (0.53, 0.55), (0.98, 1), (0.02, 1))
        for t0, t1 in [(0, 0.06), (0.12, 0.24), (0.36, 0.56), (0.72, 1)]:
            w0, w1 = 0.003 + 0.02 * t0, 0.003 + 0.02 * t1
            poly(0xFFD25E, (0.5 - w0, 0.55 + 0.45 * t0), (0.5 + w0, 0.55 + 0.45 * t0), (0.5 + w1, 0.55 + 0.45 * t1), (0.5 - w1, 0.55 + 0.45 * t1))
    elif kind == "garage":
        box(0, 0, 1, 1, 0xF4C542)
        poly(0x1A1A1A, (0.62, 0), (0.3, 0.52), (0.48, 0.52), (0.34, 1), (0.76, 0.4), (0.56, 0.4), (0.8, 0))
        poly(0xC21A1A, (0.6, 0), (0.28, 0.5), (0.46, 0.5), (0.32, 0.96), (0.74, 0.38), (0.54, 0.38), (0.78, 0))
        for _ in range(260):
            dot(r2.random(), r2.random(), 0.002 + 0.004 * r2.random(), 0x1A1A1A)
        for k in range(4):
            line(0x1A1A1A, 0.012, (0.04, 0.08 + k * 0.035), (0.24, 0.08 + k * 0.035))
    elif kind == "rain":
        vgrad(img, [0x5E7690, 0x8FA9C0, 0xC9D8E4], 0, S)
        for _ in range(90):
            x, y, n = r2.random(), r2.random(), 0.03 + 0.05 * r2.random()
            line(0xE3EDF6, 0.003, (x, y), (x - n * 0.25, y + n))
        d.pieslice([S * 0.2, S * 0.26, S * 0.8, S * 0.86], 180, 360, fill=hexc(0xE8B23A))
        for k in range(4):
            dot(0.275 + k * 0.15, 0.56, 0.075, 0x93ACC3)
        line(0x2B3D52, 0.014, (0.5, 0.26), (0.5, 0.8))
        d.arc([S * 0.4, S * 0.74, S * 0.507, S * 0.86], 0, 180, fill=hexc(0x2B3D52), width=int(S * 0.014))
    elif kind == "desk":
        box(0, 0, 1, 1, 0x2B3140)
        poly(0x59603F, (0.36, 0.3), (0.58, 0.3), (0.98, 0.78), (0.02, 0.78))
        poly(0xDCE36A, (0.4, 0.14), (0.55, 0.14), (0.64, 0.3), (0.31, 0.3))
        line(0xC7D21E, 0.014, (0.56, 0.2), (0.82, 0.42), (0.78, 0.78))
        box(0, 0.78, 1, 1, 0x8A5A33)
        for k, c in enumerate([0xE0563A, 0xF3EBD8, 0x3F7FA8]):
            box(0.12 + 0.02 * (k % 2), 0.72 - k * 0.06, 0.5 + 0.02 * (k % 2), 0.78 - k * 0.06, c, 0.008)
        poly(0xF6F2E6, (0.56, 0.78), (0.74, 0.78), (0.72, 0.72), (0.58, 0.72))
    elif kind == "moon":
        box(0, 0, 1, 1, 0xC8452B)
        dot(0.5, 0.5, 0.38, 0xF6E7CF)
        for k, x in enumerate((0.36, 0.64)):
            dot(x, 0.5, 0.1, 0x2A1A14)
            for a in range(6):
                t = a * math.pi / 3 + k * 0.3
                line(0xF6E7CF, 0.014, (x + 0.05 * math.cos(t), 0.5 + 0.05 * math.sin(t)), (x + 0.085 * math.cos(t), 0.5 + 0.085 * math.sin(t)))
            dot(x, 0.5, 0.035, 0xF6E7CF)
        line(0x2A1A14, 0.01, (0.36, 0.6), (0.64, 0.6))
    else:
        sys.exit(f"no cover called {kind}")
    return img.resize((side, side), Image.LANCZOS)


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
        "minutesPerSide": float(m["minutes"]), "tapeType": "metal",
        "created": apple_time(now - datetime.timedelta(days=3 * i)),
        "originalChecked": True,
        "wound": m["minutes"] * 60 * m["wound"], "faceUp": "a", "reversed": False,
    }
    return dress(t, cover)


def dress(t, cover):
    """The tape in its look from demo_looks.py, with its cover as the listener's own."""
    look = LOOKS[t["title"]]
    t.update({k: v for k, v in look.items() if k != "art" and v is not None})
    t["artworkFile"], t["ownCover"] = cover, True
    return t


def swift_raw_values(path, enum):
    """The JSON strings a Swift `enum X: String` decodes: the case name, or its = "raw"."""
    text = open(os.path.join(ROOT, path), encoding="utf-8").read()
    body = re.search(r"enum %s: String[^{]*\{(.*?)\n\}" % enum, text, re.S).group(1)
    raws = set()
    body = body.split("var id")[0]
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
    studio = "App/Sources/Studio/TapeLook.swift"
    enums["ink"] = swift_raw_values(model, "InkStyle")
    enums["hubs"] = swift_raw_values(model, "HubColor")
    look_enums = {k: swift_raw_values(studio, e) for k, e in {
        "tray": "CaseTray", "inside": "InsideLayout", "ribbon": "RibbonColor", "screws": "ScrewFinish",
        "sounds": "SoundCharacter", "finish": "ShellFinish", "condition": "TapeCondition",
        "casePlastic": "CasePlastic", "backLayout": "BackPanelLayout", "jcardFormat": "JCardFormat"}.items()}
    hexes = {"labelPaper", "lettering", "jcardAccent", "trayColor", "spineColor", "windowFrame", "caseTint"}
    src = open(os.path.join(ROOT, studio), encoding="utf-8").read()

    def fields(struct):
        return set(re.findall(r"^    var (\w+): [\w?]+$", re.search(r"struct %s: .*?\n}" % struct, src, re.S).group(0), re.M))
    look_fields, side_fields = fields("TapeLook"), fields("SideDesign")

    def look_ok(where, look, known, enums, shell=None):
        for k, v in look.items():
            if k not in known:
                problems.append(f"{where}: Spindle has no {k}")
            elif k in enums and v not in enums[k]:
                problems.append(f"{where}: {k} {v!r} isn't one of {sorted(enums[k])}")
            elif k in hexes and not re.fullmatch(r"#[0-9A-F]{6}", v):
                problems.append(f"{where}: {k} {v!r} isn't #RRGGBB")
        # A see-through finish only shows on plastic you can see through.
        if shell in ("black", "white", "champagne", "charcoal_matte") and look.get("finish") in ("frosted", "smoked"):
            problems.append(f"{where}: {look['finish']} doesn't show on {shell}")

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
        look = t.get("look", {})
        look_ok(where, look, look_fields, look_enums, t.get("shell"))
        look_ok(where + " side B", look.get("sideB", {}), side_fields, {"label": enums["label"], "ink": enums["ink"]})
        for k in ("minutesPerSide", "created", "wound"):
            if k in t and not isinstance(t[k], (int, float)):
                problems.append(f"{where}: {k} must be a number")
        for side in ("sideA", "sideB"):
            for j, tr in enumerate(t.get(side, [])):
                track_ok(f"{where} {side}[{j}]", tr)
    for j, tr in enumerate(loose):
        track_ok(f"looseTracks[{j}]", tr)
    # Every choice a tape can be given is on at least one of them.
    used = lambda get: {get(t) for t in tapes}
    for k, allowed in look_enums.items():
        problems += [f"no tape uses {k} {v}" for v in sorted(allowed - used(lambda t: t["look"].get(k)))]
    problems += [f"no tape uses {k}" for k in sorted(look_fields - {"coverSource"} - {k for t in tapes for k in t["look"]})]
    for k, extra in (("shell", None), ("hubs", None), ("jcard", None), ("label", "label"), ("ink", "ink")):
        seen = used(lambda t: t.get(k)) | (used(lambda t: t["look"]["sideB"][extra]) if extra else set())
        # The two printed-album labels need a real album's scan.
        problems += [f"no tape uses {k} {v}" for v in sorted(enums[k] - seen - {"original", "photo"})]
    if problems:
        sys.exit("library.json wouldn't load in Spindle:\n  " + "\n  ".join(problems))


def main(out, with_music=True):
    data = json.load(open(os.path.join(ROOT, "scripts", "demo_backup_mixtapes.json"), encoding="utf-8"))
    now = datetime.datetime(2026, 12, 20, 12, 0, tzinfo=datetime.timezone.utc)
    files = [f + ".m4a" for f, _ in DEMO]
    music = {f + ".m4a": os.path.join(ROOT, "App", "Resources", "Demo", f + ".m4a") for f, _ in DEMO}
    artwork, tapes = {}, []
    for i, m in enumerate(data["studio"] + data["mixtapes"]):
        cover = f"demo_cover_{i}.jpg"
        artwork[cover] = art(LOOKS[m["title"]]["art"])
        tapes.append(tape(m, now, i, files, cover))
    # The Demo Tape, as the app installs it, at the back of the shelf.
    loose = [track(title, "Spindle", length(music[f + ".m4a"]), f + ".m4a") for f, title in DEMO]
    longest = max(loose[0]["duration"] + loose[1]["duration"], loose[2]["duration"])
    artwork["demo_cover_tape.jpg"] = art(LOOKS["Demo Tape"]["art"])
    tapes.append(dress({
        "id": uid(), "title": "Demo Tape", "artist": "Spindle House Band", "source": "files",
        "sideA": loose[:2], "sideB": loose[2:], "minutesPerSide": math.ceil((longest + 6) / 6) / 10,
        "tapeType": "metal",
        "created": apple_time(now - datetime.timedelta(days=60)), "originalChecked": True,
        "wound": 0.0, "faceUp": "a", "reversed": False,
    }, "demo_cover_tape.jpg"))
    manifest = {"format": 1, "created": now.strftime("%Y-%m-%dT%H:%M:%SZ"), "appVersion": "1.29.76",
                "tapes": len(tapes)}
    check_library(tapes, loose)
    with zipfile.ZipFile(out, "w", zipfile.ZIP_DEFLATED) as z:
        z.writestr("manifest.json", json.dumps(manifest))
        z.writestr("library.json", json.dumps({"tapes": tapes, "looseTracks": loose}, ensure_ascii=False))
        for name, path in (music.items() if with_music else []):
            z.write(path, "Music/" + name, compress_type=zipfile.ZIP_STORED)
        for name, blob in artwork.items():
            z.writestr("Artwork/" + name, blob, compress_type=zipfile.ZIP_STORED)
    print(f"{out}: {len(tapes)} tapes, {len(artwork)} covers, {os.path.getsize(out)} bytes")


if __name__ == "__main__":
    args = [a for a in sys.argv[1:] if a != "--no-music"]
    main(args[0] if args else "Spindle Demo Tapes.spindlebackup", with_music="--no-music" not in sys.argv)
