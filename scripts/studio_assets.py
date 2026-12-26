#!/usr/bin/env python3
"""Spindle Studio: the runtime assets made from the supplied sources.

Reads the original artwork kept in design/studio-sources/assets (never changed) and
writes compact runtime copies into App/Resources/Skin:

  rooms     japanese_electronics_{portrait,landscape}.webp, record_shop_{...}.webp
  crates    crate_dark_walnut.jpg, crate_pale_ash.jpg, crate_black_ash.jpg,
            crate_brushed_aluminum.jpg (grain turned to run across, seams blended)
  players   face_<id>.webp (trimmed to the body, edge alpha made solid), face_<id>.json
            (plate size, window), height_<id>.png (region heights: 128 is the face,
            lighter stands proud, darker sinks; printed text stays flat) and, for the
            D-82, instruments_d82.json with its printed needles painted out.

Every rectangle below was measured on the source pictures (scripts in the Studio PR,
checked against overlays), in source pixels: x, y, width, height from the top left.

Needs Pillow and numpy.
Run from the repository root: python3 scripts/studio_assets.py
"""
import json
import math
import os

import numpy as np
from PIL import Image, ImageDraw, ImageFilter

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")
SRC = os.path.join(ROOT, "design", "studio-sources", "assets")
SKIN = os.path.join(ROOT, "App", "Resources", "Skin")


# MARK: rooms

def rooms():
    for name in ["japanese_electronics", "record_shop"]:
        for shape in ["portrait", "landscape"]:
            im = Image.open(os.path.join(SRC, "environments", f"{name}_{shape}.png")).convert("RGB")
            out = os.path.join(SKIN, f"{name}_{shape}.webp")
            im.save(out, "WEBP", quality=86, method=6)
            print("room", out, im.size)


# MARK: crate materials

def seamless(im, band=0.12):
    """Blend each edge into the opposite one, so the texture repeats without a line."""
    a = np.asarray(im).astype(np.float32)
    h, w = a.shape[:2]
    out = a.copy()
    bw, bh = int(w * band), int(h * band)
    # Horizontal wrap: the left band fades into what lies past the right edge.
    for i in range(bw):
        t = 0.5 * (1 - i / bw)
        out[:, i] = a[:, i] * (1 - t) + a[:, w - 1 - i] * t
        out[:, w - 1 - i] = a[:, w - 1 - i] * (1 - t) + a[:, i] * t
    a2 = out.copy()
    for j in range(bh):
        t = 0.5 * (1 - j / bh)
        out[j] = a2[j] * (1 - t) + a2[h - 1 - j] * t
        out[h - 1 - j] = a2[h - 1 - j] * (1 - t) + a2[j] * t
    return Image.fromarray(np.clip(out, 0, 255).astype(np.uint8))


def crates():
    names = {"walnut": "crate_dark_walnut", "pale_ash": "crate_pale_ash",
             "black_ash": "crate_black_ash", "brushed_aluminum": "crate_brushed_aluminum"}
    for src, dst in names.items():
        im = Image.open(os.path.join(SRC, "materials", f"{src}.png")).convert("RGB")
        # The tiles' grain runs down; the crate's boards want it across (like crate_walnut).
        im = im.transpose(Image.Transpose.ROTATE_90)
        im = seamless(im).resize((512, 512), Image.Resampling.LANCZOS)
        out = os.path.join(SKIN, dst + ".jpg")
        im.save(out, "JPEG", quality=88, optimize=True, progressive=True)
        print("crate", out)


# MARK: players

PLAYERS = {
    "s85": dict(
        src="s85_silver_front",
        body=(31, 28, 962, 1481),
        window=(303, 288, 420, 828),
        door=(84, 32, 862, 1206),
        keys=[(95, 1330, 212, 128), (318, 1330, 206, 128), (530, 1330, 210, 128), (745, 1330, 190, 128)],
        rule=(98, 186, 836, 6),
    ),
    "d82": dict(
        src="d82_component_front",
        body=(15, 81, 1954, 648),
        window=(353, 217, 657, 182),
        door=(260, 125, 844, 383),
        keys=[(294, 546, 193, 103), (492, 546, 188, 103), (688, 546, 189, 103), (881, 546, 188, 103)],
        meters=[(1180, 220, 329, 180), (1564, 220, 329, 180)],
        knob=(1539, 575, 72),
        screws=[(48, 115), (1933, 115), (48, 684), (1933, 684)],
        feet=[(70, 718, 170, 30), (1795, 718, 170, 30)],
    ),
    "t94": dict(
        src="t94_smoked_teal_front",
        body=(21, 19, 1631, 906),
        window=(436, 351, 796, 175),
        door=(242, 140, 1188, 547),
        keys=[(370, 742, 214, 145), (620, 742, 201, 145), (859, 742, 200, 145), (1096, 742, 212, 145)],
        latch=(739, 20, 193, 42),
        bumpers=[(21, 19, 215, 260), (1437, 19, 215, 260), (21, 640, 215, 285), (1437, 640, 215, 285)],
        screws=[(268, 152), (1398, 152), (268, 785), (1398, 785)],
    ),
}

# D-82 needle meters, in source pixels: the scale's pivot (below the face), the -20 end
# the needle rests past, the 0 VU and +3 VU marks (angles worked from these), and the
# cream face each needle is seen through.
D82_METERS = [
    dict(face=(1190, 230, 310, 158), pivot=(1345, 442), rest_tip=(1217, 302), zero=(1405, 290), end=(1455, 292)),
]
D82_METERS.append({k: ((v[0] + 384,) + tuple(v[1:])) for k, v in D82_METERS[0].items()})


def frac(r, ox, oy, W, H):
    x, y, w, h = r
    return [round((x - ox) / W, 5), round((y - oy) / H, 5), round(w / W, 5), round(h / H, 5)]


def angle(p, q):
    return math.degrees(math.atan2(q[1] - p[1], q[0] - p[0]))


def paint_out_needles(rgb):
    """The printed resting needles removed, so only the live ones show: along each row the
    needle (and the soft shadow it casts to its right) is filled across from the face on
    either side of it."""
    a = np.asarray(rgb).astype(np.float32).copy()
    mask = Image.new("L", rgb.size, 0)
    d = ImageDraw.Draw(mask)
    for m in D82_METERS:
        px, py = m["pivot"]
        tx, ty = m["rest_tip"]
        fx, fy, fw, fh = m["face"]
        dx, dy = tx - px, ty - py
        n = math.hypot(dx, dy)
        ux, uy = dx / n, dy / n
        tip = (px + ux * (n + 6), py + uy * (n + 6))
        t = (fy + fh - 3 - py) / uy
        base = (px + ux * t, py + uy * t)
        for off in range(0, 24, 2):
            d.line([(base[0] + off - 5, base[1]), (tip[0] + off - 5, tip[1] + off / 3)], fill=255, width=4)
    mk = np.asarray(mask) > 0
    H, W = mk.shape
    for y in range(H):
        row = mk[y]
        if not row.any():
            continue
        x = 0
        while x < W:
            if row[x]:
                x0 = x
                while x < W and row[x]:
                    x += 1
                x1 = x  # first unmasked after the run
                l = a[y, max(0, x0 - 2)]
                r = a[y, min(W - 1, x1 + 1)]
                k = x1 - x0 + 1
                for i in range(x0, x1):
                    t = (i - x0 + 1) / k
                    a[y, i] = l * (1 - t) + r * t
            else:
                x += 1
    # A breath of the face's grain back over the filled band.
    rng = np.random.default_rng(82)
    noise = rng.normal(0, 2.2, a.shape[:2])[..., None]
    a = np.where(mk[..., None], a + noise, a)
    return Image.fromarray(np.clip(a, 0, 255).astype(np.uint8))


def height_map(pid, p, W, H, ox, oy):
    """Region heights for the 3D face, drawn from the measured parts."""
    hm = Image.new("L", (W, H), 128)
    d = ImageDraw.Draw(hm)

    def R(r, grow=0):
        x, y, w, h = r
        return [x - ox - grow, y - oy - grow, x - ox + w + grow, y - oy + h + grow]

    # The cassette door: a panel standing a touch proud, a dark seam round it.
    d.rounded_rectangle(R(p["door"], 3), radius=10, fill=40)
    d.rounded_rectangle(R(p["door"]), radius=8, fill=142)
    # The window: glass set into the door.
    d.rounded_rectangle(R(p["window"], 10), radius=8, fill=112)
    d.rounded_rectangle(R(p["window"]), radius=6, fill=62)
    # Keys: caps standing up out of a dark well.
    for k in p["keys"]:
        d.rounded_rectangle(R(k, 5), radius=10, fill=70)
        d.rounded_rectangle(R(k), radius=8, fill=176)
    for m in p.get("meters", []):
        d.rounded_rectangle(R(m, 6), radius=6, fill=150)
        d.rounded_rectangle(R(m), radius=4, fill=92)
    if "knob" in p:
        cx, cy, r = p["knob"]
        cx, cy = cx - ox, cy - oy
        for i in range(r, 0, -2):
            v = int(150 + 100 * math.sqrt(max(0, 1 - (i / r) ** 2)))
            d.ellipse([cx - i, cy - i, cx + i, cy + i], fill=v)
    for (sx, sy) in p.get("screws", []):
        sx, sy = sx - ox, sy - oy
        d.ellipse([sx - 11, sy - 11, sx + 11, sy + 11], fill=150)
        d.line([sx - 7, sy, sx + 7, sy], fill=90, width=3)
    for b in p.get("bumpers", []):
        d.rounded_rectangle(R(b), radius=60, fill=184)
    if "latch" in p:
        d.rounded_rectangle(R(p["latch"]), radius=6, fill=168)
    for f in p.get("feet", []):
        d.rectangle(R(f), fill=110)
    # Soften the steps into bevels, as the existing maps do.
    hm = hm.filter(ImageFilter.GaussianBlur(1.6))
    # Outside the body: the background level, so the outline doesn't bevel inwards.
    return hm


def open_window(plate, window):
    """Cut a plate's window: the tape runs behind it. Its bezel stays, and a trace of the
    glass's own tone."""
    x, y, w, h = window
    inset = 5
    cut = Image.new("L", (plate.width * 2, plate.height * 2), 0)
    ImageDraw.Draw(cut).rounded_rectangle(
        [(x + inset) * 2, (y + inset) * 2, (x + w - inset) * 2, (y + h - inset) * 2], radius=20, fill=255)
    cut = np.asarray(cut.resize(plate.size, Image.LANCZOS)).astype(np.float32) / 255
    a = np.asarray(plate.getchannel("A")).astype(np.float32)
    plate.putalpha(Image.fromarray(np.clip(a * (1 - cut) + 26 * cut, 0, 255).astype(np.uint8)))


def players():
    for pid, p in PLAYERS.items():
        src = Image.open(os.path.join(SRC, "players", p["src"] + ".png")).convert("RGBA")
        bx, by, bw, bh = p["body"]
        if pid == "d82":
            rgb = paint_out_needles(src.convert("RGB"))
            src = Image.merge("RGBA", (*rgb.split(), src.getchannel("A")))
        plate = src.crop((bx, by, bx + bw, by + bh))
        # The generated alpha is a few percent short of solid over the whole body: make the
        # body solid and keep the soft edge outside it. (The T-94's window stays open.)
        a = np.asarray(plate.getchannel("A")).astype(np.int32)
        a = np.where(a >= 200, 255, a).astype(np.uint8)
        plate.putalpha(Image.fromarray(a))
        if pid != "t94":
            wx, wy, ww, wh = p["window"]
            open_window(plate, (wx - bx, wy - by, ww, wh))
        out = os.path.join(SKIN, f"face_{pid}.webp")
        plate.save(out, "WEBP", quality=90, method=6)
        layout = {"size": [bw, bh], "window": frac(p["window"], bx, by, bw, bh)}
        with open(os.path.join(SKIN, f"face_{pid}.json"), "w") as f:
            json.dump(layout, f)
        height_map(pid, p, bw, bh, bx, by).save(os.path.join(SKIN, f"height_{pid}.png"), optimize=True)
        geo = {
            "door": frac(p["door"], bx, by, bw, bh),
            "keys": [frac(k, bx, by, bw, bh) for k in p["keys"]],
        }
        if "latch" in p:
            geo["latch"] = frac(p["latch"], bx, by, bw, bh)
        print("player", pid, layout, geo)
        if pid == "d82":
            faces, pivots, rest, zero, end, tip = [], [], [], [], [], []
            for m in D82_METERS:
                faces.append(frac(m["face"], bx, by, bw, bh))
                pivots.append([round((m["pivot"][0] - bx) / bw, 5), round((m["pivot"][1] - by) / bh, 5)])
                rest.append(round(angle(m["pivot"], m["rest_tip"]), 2))
                zero.append(round(angle(m["pivot"], m["zero"]), 2))
                end.append(round(angle(m["pivot"], m["end"]), 2))
                tip.append(round(math.hypot(m["rest_tip"][0] - m["pivot"][0], m["rest_tip"][1] - m["pivot"][1]) / bw, 4))
            spec = {"needles": {"faces": faces, "pivots": pivots, "rest": rest, "zero": zero, "end": end,
                                "endPos": 1.0, "tip": tip, "ink": "1b1a18", "width": 0.0014}}
            with open(os.path.join(SKIN, "instruments_d82.json"), "w") as f:
                json.dump(spec, f)
            print("instruments d82", spec)


if __name__ == "__main__":
    rooms()
    crates()
    players()
