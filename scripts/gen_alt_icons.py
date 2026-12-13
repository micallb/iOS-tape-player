#!/usr/bin/env python3
"""Compose Spindle's alternate app icons from the photoreal skin parts.

Writes one AppIcon-<Name>.appiconset per icon into Assets.xcassets (1024x1024, opaque),
plus a 240 px preview per icon at App/Resources/Skin/icon_<name>.png, which Settings shows.
The default icon (AppIcon) is left alone and previewed as icon_classic.png.

A ChatGPT image named app_icon_<name>.png given to import_skin.py replaces the composed
one for that name (see ASSETS.md, "App icons"); don't re-run this script afterwards.
"""
import json
import os

from PIL import Image, ImageDraw, ImageFilter, ImageEnhance

import skin_geometry as G

ROOT = os.path.join(os.path.dirname(__file__), "..")
SKIN = os.path.join(ROOT, "App", "Resources", "Skin")
XC = os.path.join(ROOT, "App", "Resources", "Assets.xcassets")
S = 2048


def skin(name):
    for ext in ("png", "webp", "jpg"):
        p = os.path.join(SKIN, f"{name}.{ext}")
        if os.path.exists(p):
            return Image.open(p).convert("RGBA")
    raise FileNotFoundError(name)


def background(top, bottom, glow=None, noise=6):
    img = Image.new("RGB", (S, S))
    d = ImageDraw.Draw(img)
    for y in range(S):
        t = y / S
        d.line([(0, y), (S, y)], fill=tuple(int(top[i] + (bottom[i] - top[i]) * t) for i in range(3)))
    if glow:
        g = Image.new("L", (S, S), 0)
        ImageDraw.Draw(g).ellipse([S * 0.1, S * 0.02, S * 0.9, S * 0.7], fill=110)
        img = Image.composite(Image.new("RGB", (S, S), glow), img, g.filter(ImageFilter.GaussianBlur(S * 0.12)))
    # vignette
    v = Image.new("L", (S, S), 0)
    ImageDraw.Draw(v).rectangle([0, 0, S, S], fill=255)
    ImageDraw.Draw(v).ellipse([-S * 0.25, -S * 0.25, S * 1.25, S * 1.25], fill=0)
    img = Image.composite(Image.new("RGB", (S, S), (0, 0, 0)), img, v.filter(ImageFilter.GaussianBlur(S * 0.1)).point(lambda p: p * 0.55))
    # fine grain so flat colour doesn't band
    n = Image.effect_noise((S // 2, S // 2), 40).resize((S, S)).convert("RGB")
    return Image.blend(img, n, noise / 255 * 2) if noise else img


def cassette(shell="shell_clear", label="label_classic", left=17.5, right=12.0):
    """A full cassette, front view, RGBA at 20 px/mm."""
    W, H = G.SHELL_SIZE
    out = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    inside = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    m = G.window_mask((W, H), grow_mm=1.0)
    inside.paste((14, 12, 12, 255), mask=m)
    out.alpha_composite(inside)
    pack, hub = skin("tape_pack"), skin("hub")
    for (hx, hy), r in zip(G.HUBS, (left, right)):
        p = pack.resize((G.px(r * 2), G.px(r * 2)), Image.LANCZOS)
        out.alpha_composite(p, (G.px(hx - r), G.px(hy - r)))
        h = hub.resize((G.px(10.9 * 2), G.px(10.9 * 2)), Image.LANCZOS)
        out.alpha_composite(h, (G.px(hx - 10.9), G.px(hy - 10.9)))
    # only what shows through the window
    clip = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    clip.paste(out, mask=m)
    out = clip
    out.alpha_composite(skin(shell).resize((W, H), Image.LANCZOS))
    if label:
        lab = skin(label).resize(G.LABEL_SIZE, Image.LANCZOS)
        out.alpha_composite(lab, (G.px(G.LABEL_RECT[0]), G.px(G.LABEL_RECT[1])))
    return out


def face(model, tape=None, upright=False):
    """A faceplate with a cassette behind its window and its keys in the key slot."""
    plate = skin(f"face_{model}")
    meta = json.load(open(os.path.join(SKIN, f"face_{model}.json")))
    W, H = plate.size
    out = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    x, y, w, h = meta["window"]
    bx, by, bw, bh = int(x * W) - 6, int(y * H) - 6, int(w * W) + 12, int(h * H) + 12
    out.paste((8, 8, 8, 255), (bx, by, bx + bw, by + bh))
    c = tape or cassette()
    if upright:
        c = c.rotate(90, expand=True)
    sc = max(bw / c.width, bh / c.height) * 1.02
    c = c.resize((int(c.width * sc), int(c.height * sc)), Image.LANCZOS)
    ox, oy = (c.width - bw) // 2, (c.height - bh) // 2
    out.alpha_composite(c.crop((ox, oy, ox + bw, oy + bh)), (bx, by))
    if meta.get("keys"):
        kx, ky, kw, kh = meta["keys"]
        try:
            keys = skin(f"keys_{model}")
            r = (int(kx * W) - 4, int(ky * H) - 4, int(kw * W) + 8, int(kh * H) + 8)
            out.paste((10, 10, 10, 255), (r[0], r[1], r[0] + r[2], r[1] + r[3]))
            out.alpha_composite(keys.resize((r[2], r[3]), Image.LANCZOS), (r[0], r[1]))
        except FileNotFoundError:
            pass
    out.alpha_composite(plate)
    return out


def place(bg, obj, width_frac=None, height_frac=None, angle=0.0, dy=0.0):
    """Centre obj on bg with a soft contact shadow."""
    if width_frac:
        sc = S * width_frac / obj.width
    else:
        sc = S * height_frac / obj.height
    o = obj.resize((int(obj.width * sc), int(obj.height * sc)), Image.LANCZOS)
    if angle:
        o = o.rotate(angle, expand=True, resample=Image.BICUBIC)
    x, y = (S - o.width) // 2, int((S - o.height) // 2 + dy * S)
    a = o.split()[3]
    sh = Image.new("L", (S, S), 0)
    sh.paste(a.point(lambda p: p * 0.75), (x + int(S * 0.012), y + int(S * 0.035)))
    sh = sh.filter(ImageFilter.GaussianBlur(S * 0.022))
    bg = bg.convert("RGBA")
    bg.paste((0, 0, 0, 255), mask=sh)
    bg.alpha_composite(o, (x, y))
    return bg.convert("RGB")


ICONS = {
    # name: (title shown in Settings, builder)
    "Ruby": lambda: place(background((70, 18, 22), (22, 6, 10), glow=(120, 30, 34)),
                          cassette("shell_red", "label_stripes"), width_frac=0.9, angle=8),
    "Mint": lambda: place(background((222, 214, 196), (176, 166, 146), glow=(240, 234, 220), noise=4),
                          cassette("shell_mint", "label_kraft"), width_frac=0.88, angle=-6),
    "Amber": lambda: place(background((52, 34, 18), (14, 9, 6), glow=(96, 60, 22)),
                           cassette("shell_amber", "label_classic"), width_frac=0.9),
    "Sport": lambda: place(background((22, 52, 92), (6, 14, 30), glow=(36, 86, 140)),
                           face("sports84", cassette("shell_smoke", "label_minimal")), height_frac=0.86),
    "Blue": lambda: place(background((232, 120, 52), (150, 52, 22), glow=(250, 160, 80)),
                          face("hotline79", cassette("shell_clear", "label_classic"), upright=True), height_frac=0.86),
    "Boombox": lambda: place(background((112, 44, 36), (34, 12, 12), glow=(150, 70, 52)),
                             face("giant83", cassette("shell_black", "label_stripes")), width_frac=0.94, dy=0.02),
    "Gold": lambda: place(background((30, 28, 26), (6, 6, 6), glow=(60, 54, 44)),
                          face("gold83", cassette("shell_smoke", "label_minimal")), height_frac=0.84),
}


def write_set(name, img):
    d = os.path.join(XC, f"AppIcon-{name}.appiconset")
    os.makedirs(d, exist_ok=True)
    img.save(os.path.join(d, "icon-1024.png"), optimize=True)
    json.dump({"images": [{"filename": "icon-1024.png", "idiom": "universal", "platform": "ios", "size": "1024x1024"}],
               "info": {"author": "xcode", "version": 1}}, open(os.path.join(d, "Contents.json"), "w"), indent=2)


def preview(name, img):
    img.resize((240, 240), Image.LANCZOS).save(os.path.join(SKIN, f"icon_{name.lower()}.png"), optimize=True)


def main():
    classic = Image.open(os.path.join(XC, "AppIcon.appiconset", "icon-1024.png")).convert("RGB")
    preview("Classic", classic)
    only = os.environ.get("ONLY")
    for name, build in ICONS.items():
        if only and name != only:
            continue
        img = build().resize((1024, 1024), Image.LANCZOS)
        img = ImageEnhance.Contrast(img).enhance(1.04)
        write_set(name, img)
        preview(name, img)
        print("icon", name)


if __name__ == "__main__":
    main()
