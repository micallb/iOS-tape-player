#!/usr/bin/env python3
"""Where the working instruments are on each photographed plate.

Writes App/Resources/Skin/instruments_<id>.json for every plate that shows a tape
counter or level meters, measured in plate pixels from face_<id>.webp and stored as
fractions of the plate:

  counter  the counter window's digits: rect, digit count, ink, background, slant
  leds     LED bar meters: one list of segment rects per channel, the level (dB, 0 =
           0 VU) each segment lights at, its lit and unlit colours, and the area to
           cover first (so the photo's own lit segments never show through)
  needles  moving-coil meters: the face each needle is clipped to, its pivot, its
           angle at rest, where its red zone starts (0 VU, or +3 where "zeroPos" says
           so) and at the end of the scale (degrees, y down), the needle's length, ink
           and width

The printed needles were painted out of face_reporter80/chrome80/giant83/street85
(OpenCV inpainting along the resting needle) so only the live one shows; re-importing
those plates brings the printed needles back.

Run from the repository root: python3 scripts/plate_instruments.py
"""
import json
import os

from PIL import Image

SKIN = os.path.join(os.path.dirname(__file__), "..", "App", "Resources", "Skin")


def frac(rect, W, H):
    x, y, w, h = rect
    return [round(x / W, 5), round(y / H, 5), round(w / W, 5), round(h / H, 5)]


def hexa(c):
    return "%02x%02x%02x" % tuple(int(v) for v in c[:3])


def interp(x, pts):
    """Piecewise-linear lookup in [(x, y), ...] sorted by x."""
    if x <= pts[0][0]:
        return pts[0][1]
    for (x0, y0), (x1, y1) in zip(pts, pts[1:]):
        if x <= x1:
            return y0 + (y1 - y0) * (x - x0) / max(x1 - x0, 1e-9)
    return pts[-1][1]


def bar(img, x0, x1, ys, count, scale, gap=0.18, on=None, off=None, pad=4, bg=None):
    """A horizontal LED bar per channel: `count` even segments from x0 to x1 at each
    (top, bottom) in `ys`. `scale` is [(x pixel of a printed label, its dB), ...]."""
    W, H = img.size
    pitch = (x1 - x0) / count
    chans, covers, db, ons, offs = [], [], [], [], []
    for i in range(count):
        cx = x0 + pitch * (i + 0.5)
        db.append(round(interp(cx, scale), 2))
        cy = (ys[0][0] + ys[0][1]) / 2
        sample = img.getpixel((int(cx), int(cy)))
        lit = on(i, sample) if on else sample
        ons.append(hexa(lit))
        offs.append(hexa(off(i, lit)) if off else hexa([v * 0.16 for v in lit[:3]]))
    for top, bottom in ys:
        segs = []
        for i in range(count):
            sx = x0 + pitch * i + pitch * gap / 2
            segs.append(frac((sx, top, pitch * (1 - gap), bottom - top), W, H))
        chans.append(segs)
        covers.append(frac((x0 - pad, top - pad, x1 - x0 + 2 * pad, bottom - top + 2 * pad), W, H))
    return {"segments": chans, "db": db, "on": ons, "off": offs, "cover": covers, "bg": bg}


def column(img, xs, rows, labels, lit, off):
    """Vertical LED columns: each channel's (left, right) in `xs`, the segments' (top,
    bottom) in `rows`, top first; `labels` is [(y pixel of a printed label, its dB)]."""
    W, H = img.size
    pts = sorted(labels)
    db = [round(interp((t + b) / 2, pts), 2) for t, b in rows]
    chans = [[frac((l, t, r - l, b - t), W, H) for t, b in rows] for l, r in xs]
    return {"segments": chans, "db": db, "on": [lit] * len(rows), "off": [off] * len(rows),
            "cover": [], "bg": None}


def main():
    out = {}

    img = Image.open(os.path.join(SKIN, "face_dragon82.webp")).convert("RGB")
    W, H = img.size
    out["dragon82"] = {
        "counter": {"rect": frac((714, 131, 113, 35), W, H), "cover": frac((711, 128, 119, 41), W, H),
                    "digits": 4, "ink": "ff3b22", "bg": "0d0b0a", "slant": 0.12},
        "leds": bar(img, 915, 1261, [(113, 123), (142, 152)], 22,
                    [(923, -40), (964, -30), (1010, -20), (1057, -10), (1103, -5), (1144, 0),
                     (1183, 3), (1218, 5), (1252, 8)],
                    on=lambda i, s: (255, 59, 34), off=lambda i, c: (74, 23, 18), bg="161412"),
    }

    img = Image.open(os.path.join(SKIN, "face_es88.webp")).convert("RGB")
    W, H = img.size
    es_scale = [(773, -40), (826, -30), (874, -20), (927, -10), (973, -4), (1012, 0),
                (1041, 2), (1077, 4), (1119, 6)]
    out["es88"] = {
        "counter": {"rect": frac((713, 226, 88, 29), W, H), "cover": frac((709, 222, 96, 37), W, H),
                    "digits": 4, "ink": "e6ebe8", "bg": "0a0806", "slant": 0.1},
        "leds": bar(img, 756, 1129, [(137, 146), (161, 170)], 44, es_scale, gap=0.24,
                    on=lambda i, s: (232, 26, 33) if s[0] > s[1] * 1.6 else (218, 224, 220),
                    off=lambda i, c: (58, 10, 12) if c[0] > c[1] * 1.6 else (40, 42, 40), bg="0a0605"),
    }

    img = Image.open(os.path.join(SKIN, "face_silver79.webp")).convert("RGB")
    W, H = img.size
    out["silver79"] = {
        "leds": bar(img, 704, 1042, [(94, 106), (152, 164)], 21,
                    [(699, -40), (749, -30), (798, -20), (849, -10), (894, -5), (931, 0),
                     (968, 3), (1011, 6), (1042, 8)],
                    gap=0.16, bg="15100e"),
    }

    img = Image.open(os.path.join(SKIN, "face_fieldpro84.webp")).convert("RGB")
    rows = [(483, 495.5), (500.5, 505.5), (510.5, 522), (528, 540.5), (548, 560.5), (568, 580.5),
            (588, 600.5), (608, 620.5), (628, 640.5), (648, 660.5), (667, 679)]
    out["fieldpro84"] = {
        "leds": column(img, [(1273, 1296), (1395.5, 1418.5)], rows,
                       [(488, 6), (518, 3), (553, 0), (592, -5), (631.5, -10), (670.5, -20)],
                       "ff3a2e", "5b584d"),
    }

    meters = {
        "reporter80": {"faces": [[0.61775, 0.49823, 0.157, 0.15112], [0.79386, 0.49941, 0.15768, 0.14994]],
                       "pivots": [[0.69625, 0.71668], [0.8727, 0.71698]], "rest": [-125.8, -125.88],
                       "zero": [-72.38, -72.49], "end": [-54.97, -55.15], "endPos": 1.26,
                       "tip": [0.1206, 0.1205], "ink": "160a00", "width": 0.0013},
        "chrome80": {"faces": [[0.3644, 0.3868, 0.1283, 0.1], [0.5087, 0.3868, 0.1279, 0.1]],
                     "pivots": [[0.42986, 0.51968], [0.57916, 0.53051]], "rest": [-132.23, -131.84],
                     "zero": [-63.69, -71.55], "end": [-49.12, -57.15], "endPos": 1.26,
                     "tip": [0.0786, 0.079], "ink": "1a1814", "width": 0.0011},
        "giant83": {"faces": [[0.1629, 0.2256, 0.1106, 0.0894], [0.2869, 0.2256, 0.1106, 0.0894]],
                    "pivots": [[0.23257, 0.36812], [0.35456, 0.36812]], "rest": [-132.88, -132.88],
                    "zero": [-81.13, -81.13], "zeroPos": 1.0, "end": [-65.5, -65.5], "endPos": 1.41,
                    "tip": [0.06, 0.06], "ink": "1e1a18", "width": 0.0009},
        "street85": {"faces": [[0.498, 0.3325, 0.1027, 0.1014], [0.6074, 0.3325, 0.1011, 0.1014]],
                     "pivots": [[0.55268, 0.45299], [0.65971, 0.45205]], "rest": [-125.82, -125.73],
                     "zero": [-75.56, -74.92], "end": [-50.8, -50.14], "endPos": 1.41,
                     "tip": [0.0585, 0.0587], "ink": "c8302c", "width": 0.0013},
    }
    for pid, m in meters.items():
        out.setdefault(pid, {})["needles"] = m

    for pid, spec in out.items():
        with open(os.path.join(SKIN, f"instruments_{pid}.json"), "w") as fh:
            json.dump(spec, fh, separators=(",", ":"))
        print("wrote", pid)


if __name__ == "__main__":
    main()
