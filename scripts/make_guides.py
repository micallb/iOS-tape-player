#!/usr/bin/env python3
"""Draw layout guide images to attach to the ChatGPT image prompts (docs/asset-guides/).

Magenta (#FF00FF) means "leave this exactly magenta": it becomes transparent in the app.
"""
import os

from PIL import Image, ImageDraw

import skin_geometry as g

OUT = os.path.join(os.path.dirname(__file__), "..", "docs", "asset-guides")
MAGENTA = (255, 0, 255)


def shell_guide():
    img = Image.new("RGB", g.SHELL_SIZE, MAGENTA)
    d = ImageDraw.Draw(img)
    d.rounded_rectangle([0, 0, g.SHELL_SIZE[0] - 1, g.SHELL_SIZE[1] - 1], radius=g.px(3.2), fill=(150, 150, 155))
    d.polygon([(g.px(x), g.px(y)) for x, y in g.TRAPEZOID], fill=(125, 125, 130))
    lx0, ly0, lx1, ly1 = g.LABEL_RECT
    d.rounded_rectangle([g.px(lx0), g.px(ly0), g.px(lx1), g.px(ly1)], radius=g.px(2.2), outline=(90, 90, 95), width=6)
    for x, y in g.SCREWS:
        r = g.px(1.55)
        d.ellipse([g.px(x) - r, g.px(y) - r, g.px(x) + r, g.px(y) + r], fill=(210, 210, 215), outline=(60, 60, 60), width=4)
    img.paste(MAGENTA, mask=g.window_mask(g.SHELL_SIZE))
    img.save(os.path.join(OUT, "guide_shell.png"))


def label_guide():
    img = Image.new("RGB", g.LABEL_SIZE, (240, 234, 218))
    origin = (g.LABEL_RECT[0], g.LABEL_RECT[1])
    img.paste(MAGENTA, mask=g.window_mask(g.LABEL_SIZE, origin))
    d = ImageDraw.Draw(img)
    # band zone below the window, title zone above it (light hints only)
    d.rectangle([0, g.px(36 - origin[1]), g.LABEL_SIZE[0], g.px(41 - origin[1])], outline=(200, 190, 170), width=3)
    d.rectangle([g.px(3), g.px(1.5), g.LABEL_SIZE[0] - g.px(3), g.px(14)], outline=(200, 190, 170), width=3)
    img.save(os.path.join(OUT, "guide_label.png"))


def hub_guide():
    s = 800
    img = Image.new("RGB", (s, s), MAGENTA)
    d = ImageDraw.Draw(img)
    d.ellipse([0, 0, s - 1, s - 1], fill=(235, 233, 228))
    hole = s / 2 * (4.1 / 10.9)
    c = s / 2
    d.ellipse([c - hole, c - hole, c + hole, c + hole], fill=MAGENTA)
    img.save(os.path.join(OUT, "guide_hub.png"))


def pack_guide():
    s = 1000
    img = Image.new("RGB", (s, s), MAGENTA)
    d = ImageDraw.Draw(img)
    d.ellipse([0, 0, s - 1, s - 1], fill=(80, 50, 30))
    img.save(os.path.join(OUT, "guide_tape_pack.png"))


if __name__ == "__main__":
    os.makedirs(OUT, exist_ok=True)
    shell_guide()
    label_guide()
    hub_guide()
    pack_guide()
    print("guides written to", os.path.abspath(OUT))
