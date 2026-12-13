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
    r"browser_surface": ((1200, 1800), "opaque"),
    r"backdrop": ((1200, 1800), "opaque"),
    r"jcard_paper": ((1000, 1000), "opaque"),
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
        if name.lower() == "app_icon.png" or stem == "app_icon":
            icon = Image.open(io.BytesIO(data)).convert("RGB").resize((1024, 1024), Image.LANCZOS)
            icon.save(os.path.join(ROOT, "App", "Resources", "Assets.xcassets", "AppIcon.appiconset", "icon-1024.png"))
            icon.resize((512, 512), Image.LANCZOS).save(os.path.join(ROOT, "docs", "icon.png"))
            done.append("app_icon")
            continue
        if not match:
            skipped.append(name)
            continue
        size, mode = match[1]
        out = process(Image.open(io.BytesIO(data)), size, mode)
        for old in (".png", ".jpg"):
            if os.path.exists(os.path.join(OUT, stem + old)):
                os.remove(os.path.join(OUT, stem + old))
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
