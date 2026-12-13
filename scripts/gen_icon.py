#!/usr/bin/env python3
"""Draw the Spindle app icon (1024x1024, no alpha) with Pillow."""
import os

from PIL import Image, ImageDraw, ImageFilter

S = 2048  # supersample, downscaled at the end
ROOT = os.path.join(os.path.dirname(__file__), "..")


def lerp(a, b, t):
    return tuple(int(a[i] + (b[i] - a[i]) * t) for i in range(3))


def vgrad(w, h, top, bottom):
    img = Image.new("RGB", (w, h))
    d = ImageDraw.Draw(img)
    for y in range(h):
        d.line([(0, y), (w, y)], fill=lerp(top, bottom, y / h))
    return img


def main():
    img = vgrad(S, S, (44, 40, 52), (14, 12, 18))
    d = ImageDraw.Draw(img)

    # cassette body
    cw, ch = int(S * 0.84), int(S * 0.84 / 1.574)
    x0, y0 = (S - cw) // 2, (S - ch) // 2 + 30
    shadow = Image.new("L", (S, S), 0)
    ImageDraw.Draw(shadow).rounded_rectangle([x0 + 10, y0 + 60, x0 + cw + 10, y0 + ch + 70], 70, fill=170)
    img.paste((0, 0, 0), mask=shadow.filter(ImageFilter.GaussianBlur(50)))
    body = vgrad(cw, ch, (58, 56, 62), (28, 27, 31))
    mask = Image.new("L", (cw, ch), 0)
    ImageDraw.Draw(mask).rounded_rectangle([0, 0, cw - 1, ch - 1], 64, fill=255)
    img.paste(body, (x0, y0), mask)
    d.rounded_rectangle([x0 + 8, y0 + 8, x0 + cw - 8, y0 + ch - 8], 58, outline=(90, 88, 96), width=6)

    # label
    lx0, ly0, lx1, ly1 = x0 + cw * 0.09, y0 + ch * 0.07, x0 + cw * 0.91, y0 + ch * 0.72
    d.rounded_rectangle([lx0, ly0, lx1, ly1], 34, fill=(238, 228, 206))
    band_y = ly0 + (ly1 - ly0) * 0.62
    d.rectangle([lx0, band_y, lx1, band_y + 70], fill=(233, 108, 46))
    d.rectangle([lx0, band_y + 70, lx1, band_y + 120], fill=(245, 170, 60))
    d.rounded_rectangle([lx0, band_y + 120, lx1, ly1], 34, fill=(238, 228, 206))
    d.rectangle([lx0, band_y + 120, lx1, band_y + 150], fill=(238, 228, 206))
    for i in range(3):
        yy = ly0 + 90 + i * 70
        d.line([(lx0 + 60, yy), (lx1 - 60, yy)], fill=(200, 190, 170), width=5)

    # window + reels
    cy = y0 + ch * 0.43
    wx0, wx1 = x0 + cw * 0.25, x0 + cw * 0.75
    packs = img.copy()
    dp = ImageDraw.Draw(packs)
    dp.rounded_rectangle([wx0, cy - 115, wx1, cy + 115], 115, fill=(22, 18, 16))
    for cx in (x0 + cw * 0.29, x0 + cw * 0.71):
        r_pack = 150 if cx < x0 + cw / 2 else 105
        dp.ellipse([cx - r_pack, cy - r_pack, cx + r_pack, cy + r_pack], fill=(70, 44, 28))
    win = Image.new("L", (S, S), 0)
    ImageDraw.Draw(win).rounded_rectangle([wx0, cy - 115, wx1, cy + 115], 115, fill=255)
    img = Image.composite(packs, img, win)
    d = ImageDraw.Draw(img)
    for cx in (x0 + cw * 0.29, x0 + cw * 0.71):
        d.ellipse([cx - 78, cy - 78, cx + 78, cy + 78], fill=(242, 240, 236))
        d.ellipse([cx - 40, cy - 40, cx + 40, cy + 40], fill=(30, 28, 32))
        for k in range(6):
            import math
            a = k * math.pi / 3
            px, py = cx + math.cos(a) * 40, cy + math.sin(a) * 40
            d.ellipse([px - 13, py - 13, px + 13, py + 13], fill=(242, 240, 236))
    d.rounded_rectangle([wx0, cy - 115, wx1, cy + 115], 115, outline=(60, 55, 50), width=6)

    # bottom trapezoid + screws
    by = y0 + ch * 0.79
    d.polygon([(x0 + cw * 0.2, by), (x0 + cw * 0.8, by), (x0 + cw * 0.85, y0 + ch - 6), (x0 + cw * 0.15, y0 + ch - 6)], fill=(40, 39, 44))
    for sx, sy in [(x0 + 55, y0 + 55), (x0 + cw - 55, y0 + 55), (x0 + 55, y0 + ch - 55), (x0 + cw - 55, y0 + ch - 55), (x0 + cw / 2, y0 + ch - 75)]:
        d.ellipse([sx - 22, sy - 22, sx + 22, sy + 22], fill=(160, 160, 168))
        d.line([(sx - 14, sy), (sx + 14, sy)], fill=(70, 70, 76), width=6)
        d.line([(sx, sy - 14), (sx, sy + 14)], fill=(70, 70, 76), width=6)

    # top gloss
    gloss = Image.new("L", (S, S), 0)
    ImageDraw.Draw(gloss).ellipse([-S * 0.3, -S * 0.75, S * 1.3, S * 0.42], fill=26)
    img.paste((255, 255, 255), mask=gloss.filter(ImageFilter.GaussianBlur(30)))

    out = img.resize((1024, 1024), Image.LANCZOS).convert("RGB")
    out.save(os.path.join(ROOT, "App", "Resources", "Assets.xcassets", "AppIcon.appiconset", "icon-1024.png"))
    os.makedirs(os.path.join(ROOT, "docs"), exist_ok=True)
    out.resize((512, 512), Image.LANCZOS).save(os.path.join(ROOT, "docs", "icon.png"))
    print("icon written")


if __name__ == "__main__":
    main()
