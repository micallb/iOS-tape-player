#!/usr/bin/env python3
"""Turn the ChatGPT-generated images into app-ready skin files.

    python3 scripts/import_skin.py path/to/assets.zip   (or a folder)

* Files are matched by name (see ASSETS.md), e.g. shell_smoke.png, label_kraft.png.
* Pure magenta (#FF00FF) backgrounds/windows are keyed out to transparency with soft,
  de-spilled edges.
* Shells and labels are cropped to the cassette, resized to exact size, and the window is
  punched at the exact place the app draws reels, so imperfect AI geometry still lines up.
* Output goes to App/Resources/Skin/ as PNG.
"""
import io
import json
import os
import re
import sys
import zipfile

import numpy as np
from PIL import Image, ImageFilter

import skin_geometry as g

ROOT = os.path.join(os.path.dirname(__file__), "..")
OUT = os.path.join(ROOT, "App", "Resources", "Skin")

# name -> (size, mode)  mode: shell | label | disc | key | opaque
# Sizes are chosen for ~3x phone displays while keeping the IPA small.
SHELL_OUT = (1406, 893)    # 14 px/mm
LABEL_OUT = (1154, 580)
SPECS = {
    r"shell_(smoke|black|clear|white|red|cobalt|amber|mint|pink)": (SHELL_OUT, "shell"),
    r"label_(classic|stripes|kraft|minimal)": (LABEL_OUT, "label"),
    r"deck_(silver|graphite|sport|cobalt|pearl)": ((1000, 1500), "opaque"),
    r"key_(up|down)": ((360, 360), "key"),
    r"vu_face": ((800, 440), "opaque"),
    r"hub": ((420, 420), "disc"),
    r"tape_pack": ((700, 700), "disc"),
    r"player_[a-z0-9]+": ((1000, 1500), "opaque"),
    # Photoreal faceplates of real machines (see ASSETS.md, "Faceplates"). Size is the
    # longest side; the real proportions are kept.
    r"face_[a-z0-9]+": ((1600, 1600), "plate"),
    r"keys_[a-z0-9]+": ((1400, 1400), "keys"),
    r"browser_surface": ((1200, 1800), "opaque"),
    r"backdrop": ((1200, 1800), "opaque"),
    r"jcard_blank": ((1000, 1000), "opaque"),
    r"crate_front": ((1600, 400), "opaque"),
    r"brushed_metal": ((900, 900), "opaque"),
}


def key_magenta(img):
    """RGBA with magenta removed; edge pixels get partial alpha and spill removed."""
    a = np.asarray(img.convert("RGB")).astype(np.float32) / 255
    r, gch, b = a[..., 0], a[..., 1], a[..., 2]
    # "magenta-ness": high red & blue, low green
    m = np.clip((np.minimum(r, b) - gch - 0.25) / 0.35, 0, 1)
    alpha = 1 - m
    # despill: pull red/blue down toward green where they exceed it
    spill = np.clip(np.minimum(r, b) - gch, 0, 1) * (1 - alpha * 0.6)
    r2 = np.clip(r - spill * 0.8, 0, 1)
    b2 = np.clip(b - spill * 0.8, 0, 1)
    out = np.dstack([r2, gch, b2, alpha])
    rgba = Image.fromarray((out * 255).astype(np.uint8), "RGBA")
    # tighten the matte a hair so no pink fringe survives
    a_ch = rgba.getchannel("A").filter(ImageFilter.MinFilter(3))
    rgba.putalpha(a_ch)
    return rgba


def crop_to_content(rgba):
    bbox = rgba.getchannel("A").point(lambda v: 255 if v > 40 else 0).getbbox()
    return rgba.crop(bbox) if bbox else rgba


def process(img, size, mode):
    if mode == "opaque":
        img = img.convert("RGB")
        # cover-fit then center-crop
        sw, sh = img.size
        k = max(size[0] / sw, size[1] / sh)
        img = img.resize((round(sw * k), round(sh * k)), Image.LANCZOS)
        x = (img.width - size[0]) // 2
        y = (img.height - size[1]) // 2
        return img.crop((x, y, x + size[0], y + size[1]))
    rgba = crop_to_content(key_magenta(img))
    rgba = rgba.resize(size, Image.LANCZOS)
    if mode == "shell":
        hole = g.window_mask(size, (0, 0), size[0] / g.W_MM)
        a = np.asarray(rgba.getchannel("A")).copy()
        a[np.asarray(hole) > 0] = 0
        rgba.putalpha(Image.fromarray(a))
    elif mode == "label":
        scale = size[0] / (g.LABEL_RECT[2] - g.LABEL_RECT[0])
        hole = g.window_mask(size, (g.LABEL_RECT[0], g.LABEL_RECT[1]), scale)
        a = np.asarray(rgba.getchannel("A")).copy()
        a[np.asarray(hole) > 0] = 0
        rgba.putalpha(Image.fromarray(a))
    elif mode == "disc":
        circle = Image.new("L", size, 0)
        from PIL import ImageDraw
        ImageDraw.Draw(circle).ellipse([1, 1, size[0] - 2, size[1] - 2], fill=255)
        a = np.minimum(np.asarray(rgba.getchannel("A")), np.asarray(circle))
        rgba.putalpha(Image.fromarray(a.astype(np.uint8)))
    return rgba


def _components(mask):
    from scipy import ndimage
    lab, n = ndimage.label(mask)
    out = []
    for i, sl in enumerate(ndimage.find_objects(lab), start=1):
        if sl is None:
            continue
        ys, xs = sl
        area = int((lab[sl] == i).sum())
        out.append({"x": xs.start, "y": ys.start, "w": xs.stop - xs.start, "h": ys.stop - ys.start,
                    "area": area, "touches": xs.start == 0 or ys.start == 0
                    or xs.stop == mask.shape[1] or ys.stop == mask.shape[0]})
    return out


def _fit_long(rgba, longest):
    k = longest / max(rgba.size)
    if k < 1:
        rgba = rgba.resize((round(rgba.width * k), round(rgba.height * k)), Image.LANCZOS)
    return rgba


def process_plate(img, longest):
    """A machine's face on magenta, with its cassette window (and, on decks and boomboxes,
    its row of transport keys) also painted magenta. The magenta is keyed out; the holes
    inside the machine are measured so the app can put the live cassette and working
    keys behind them. Returns (rgba, layout dict)."""
    rgba = _fit_long(crop_to_content(key_magenta(img)), longest)
    a = np.asarray(rgba.getchannel("A"))
    from scipy import ndimage
    lab, _ = ndimage.label(a < 128)
    W, H = rgba.size
    total = W * H
    holes = []
    for c, i in zip(_components(a < 128), range(1, lab.max() + 1)):
        if c["touches"]:
            continue
        c["id"] = i
        c["aspect"] = c["w"] / max(c["h"], 1)
        # The gap under a carrying handle is enclosed too, but it is background: keep it.
        c["handle"] = c["y"] < H * 0.13
        holes.append(c)

    def norm(c):
        return [round(c["x"] / W, 5), round(c["y"] / H, 5), round(c["w"] / W, 5), round(c["h"] / H, 5)]

    usable = [c for c in holes if not c["handle"] and c["area"] > total * 0.004]
    if not usable:
        raise ValueError("no cassette window found: paint the window magenta (#FF00FF)")
    # The window: the most cassette-shaped opening (on twin decks, the first deck); slot
    # windows like the WM-DD9's are simply the biggest opening.
    shaped = [c for c in usable if c["aspect"] < 3.5] or usable
    biggest = max(c["area"] for c in shaped)
    window = sorted((c for c in shaped if c["area"] >= biggest * 0.8),
                    key=lambda c: (round(c["y"] / H, 1), c["x"]))[0]
    rest = [c for c in usable if c is not window]
    def twin(c):  # a second deck the same size and shape as the first
        return abs(c["area"] / window["area"] - 1) < 0.25 and abs(c["aspect"] / window["aspect"] - 1) < 0.25
    slots = [c for c in rest if c["aspect"] > 2.2 and not twin(c)]
    keys = max(slots, key=lambda c: c["area"]) if slots else None

    # Any other opening (a second deck, stray specks) becomes an empty dark compartment.
    px = np.asarray(rgba).copy()
    for c in holes:
        if c is window or c is keys or c["handle"]:
            continue
        m = lab == c["id"]
        m = ndimage.binary_dilation(m, iterations=2) & (px[..., 3] < 250)
        ys = np.nonzero(m)[0]
        shade = 14 + 10 * (ys - c["y"]) / max(c["h"], 1)
        px[m, 0] = px[m, 1] = px[m, 2] = shade.astype(np.uint8)
        px[m, 3] = 255
    rgba = Image.fromarray(px, "RGBA")

    layout = {"size": [W, H], "window": norm(window)}
    if keys is not None:
        layout["keys"] = norm(keys)
    return rgba, layout


def process_keys(img, longest):
    """Five transport keys side by side on magenta, with magenta gaps between them.
    Returns the strip and each key's rectangle, left to right."""
    rgba = _fit_long(crop_to_content(key_magenta(img)), longest)
    a = np.asarray(rgba.getchannel("A"))
    from scipy import ndimage
    solid = ndimage.binary_closing(a > 128, iterations=2)
    comps = sorted(_components(solid), key=lambda c: -c["area"])[:5]
    if len(comps) < 5:
        raise ValueError(f"found {len(comps)} keys, expected 5 separate keys")
    comps.sort(key=lambda c: c["x"])
    W, H = rgba.size
    rects = [[round(c["x"] / W, 5), round(c["y"] / H, 5), round(c["w"] / W, 5), round(c["h"] / H, 5)] for c in comps]
    return rgba, {"size": [W, H], "keys": rects}


def iter_inputs(src):
    if os.path.isdir(src):
        for dp, _, fs in os.walk(src):
            for f in fs:
                with open(os.path.join(dp, f), "rb") as fh:
                    yield f, fh.read()
    else:
        with zipfile.ZipFile(src) as z:
            for n in z.namelist():
                if not n.endswith("/") and "__MACOSX" not in n:
                    yield os.path.basename(n), z.read(n)


def main(src):
    os.makedirs(OUT, exist_ok=True)
    done, skipped = [], []
    for name, data in iter_inputs(src):
        stem, ext = os.path.splitext(name.lower())
        if ext not in (".png", ".jpg", ".jpeg", ".webp"):
            continue
        stem = stem.replace("-", "_").replace(" ", "_")
        match = next(((pat, spec) for pat, spec in SPECS.items() if re.fullmatch(pat, stem)), None)
        if stem == "app_icon":
            icon = Image.open(io.BytesIO(data)).convert("RGB").resize((1024, 1024), Image.LANCZOS)
            icon.save(os.path.join(ROOT, "App", "Resources", "Assets.xcassets", "AppIcon.appiconset", "icon-1024.png"))
            icon.resize((512, 512), Image.LANCZOS).save(os.path.join(ROOT, "docs", "icon.png"))
            icon.resize((240, 240), Image.LANCZOS).save(os.path.join(OUT, "icon_classic.png"))
            done.append("app_icon")
            continue
        alt = re.fullmatch(r"app_icon_([a-z]+)", stem)
        if alt:
            # One of the alternate icons Settings offers (AppIcon-<Name>, see gen_alt_icons.py).
            pretty = alt.group(1).capitalize()
            d = os.path.join(ROOT, "App", "Resources", "Assets.xcassets", f"AppIcon-{pretty}.appiconset")
            if not os.path.isdir(d):
                skipped.append(name + " (no such icon in Settings)")
                continue
            icon = Image.open(io.BytesIO(data)).convert("RGB").resize((1024, 1024), Image.LANCZOS)
            icon.save(os.path.join(d, "icon-1024.png"))
            icon.resize((240, 240), Image.LANCZOS).save(os.path.join(OUT, f"icon_{alt.group(1)}.png"))
            done.append(stem)
            continue
        if not match:
            skipped.append(name)
            continue
        size, mode = match[1]
        for old in (".png", ".jpg", ".webp", ".json"):
            if os.path.exists(os.path.join(OUT, stem + old)):
                os.remove(os.path.join(OUT, stem + old))
        if mode in ("plate", "keys"):
            try:
                fn = process_plate if mode == "plate" else process_keys
                out, layout = fn(Image.open(io.BytesIO(data)), size[0])
            except ValueError as e:
                skipped.append(f"{name} ({e})")
                continue
            # Lossy WebP keeps photographic plates with alpha small (~10x smaller than PNG).
            out.save(os.path.join(OUT, stem + ".webp"), quality=88, method=6)
            with open(os.path.join(OUT, stem + ".json"), "w") as fh:
                json.dump(layout, fh)
            done.append(stem)
            continue
        out = process(Image.open(io.BytesIO(data)), size, mode)
        if mode == "opaque":
            out.save(os.path.join(OUT, stem + ".jpg"), quality=86, optimize=True, progressive=True)
        else:
            out.save(os.path.join(OUT, stem + ".png"), optimize=True)
        done.append(stem)
    print("imported:", ", ".join(sorted(done)) or "nothing")
    if skipped:
        print("ignored (name not recognised):", ", ".join(skipped))


if __name__ == "__main__":
    if len(sys.argv) != 2:
        sys.exit(__doc__)
    main(sys.argv[1])
