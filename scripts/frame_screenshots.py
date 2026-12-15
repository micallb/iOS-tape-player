#!/usr/bin/env python3
"""Captioned marketing frames from the raw simulator screenshots.

    python3 scripts/frame_screenshots.py marketing/screenshots marketing/framed

Each entry in SLIDES puts one screenshot under a headline on a warm dark backdrop,
at App Store size (iPhone 6.9": 1320x2868, iPad 13": 2064x2752).
Needs Pillow and the Inter Display font (any bold font works: pass --font).
"""
import argparse
import os
import sys

from PIL import Image, ImageChops, ImageDraw, ImageFilter, ImageFont

SIZES = {"iphone-6.9": (1320, 2868), "ipad-13": (2064, 2752), "iphone-duo": (2064, 2752)}

# device, screenshot, headline, subhead, accent (r, g, b). The tape-editor shots aren't
# used: they show the ChatGPT button, and third-party names don't belong in App Store art.
SLIDES = [
    ("iphone-6.9", "01-hotline-playing", "A cassette player\nin your pocket", "Real reels. Real physics. Real clunk.", (247, 120, 26)),
    ("iphone-6.9", "17-shelf-rack", "Your music,\non tape", "Turn albums and playlists into cassettes", (232, 74, 112)),
    ("iphone-6.9", "21-jcard-tracklist", "Tap a song\non the J-card", "The deck winds right to it", (240, 180, 60)),
    ("iphone-6.9", "02-street-boombox", "Pick your\nmachine", "20 portables, boomboxes and hi-fi decks", (250, 64, 115)),
    ("iphone-6.9", "19-crate-3d", "Flick through\nthe crate", "Solid cases you can pull out and turn over", (90, 160, 240)),
    ("iphone-6.9", "18-shelf-half", "Pull a tape.\nDrop it in.", "Your shelf, one swipe from the player", (110, 210, 170)),
    ("iphone-6.9", "22-booklet", "Open the case", "J-card, liner notes and the tape itself", (200, 120, 240)),
    ("iphone-6.9", "15-hotline-3d", "Turn it round.\nPress the keys.", "A solid machine you can zoom into", (247, 120, 26)),
    ("iphone-6.9", "05-azimuth-deck", "Hiss, flutter\nand Type IV EQ", "Tape character, if you want it", (255, 175, 50)),
    ("iphone-6.9", "03-sports", "Built for\nthe weekend", "Every key latches. Auto-reverse included.", (250, 200, 20)),
    ("ipad-13", "01-studio-playing", "A studio deck\non the big screen", "Your shelf beside the player, all live", (247, 120, 26)),
    ("ipad-13", "02-studio-boombox-crate3d", "Crate digging,\nthe real way", "Flick through solid cases, drop one in", (250, 64, 115)),
    ("ipad-13", "03-studio-deck-jcard", "Tap a song\non the J-card", "The deck winds right to it", (240, 180, 60)),
    ("ipad-13", "04-studio-booklet", "Open the case", "J-card, liner notes and the tape itself", (200, 120, 240)),
    ("ipad-13", "06-studio-sports", "Built for\nthe weekend", "Every key latches. Auto-reverse included.", (250, 200, 20)),
    ("ipad-13", "11-studio-azimuth", "Hiss, flutter\nand Type IV EQ", "Tape character, if you want it", (255, 175, 50)),
    ("ipad-13", "10-studio-titanium", "Pick your\nmachine", "20 portables, boomboxes and hi-fi decks", (110, 210, 170)),
]


def font(path, size):
    try:
        return ImageFont.truetype(path, size)
    except OSError:
        return ImageFont.load_default(size)


def backdrop(w, h, accent):
    """Warm near-black, with a soft glow of the slide's colour behind the screenshot."""
    bg = Image.new("RGB", (w, h), (14, 12, 16))
    glow = Image.new("RGB", (w, h), (0, 0, 0))
    d = ImageDraw.Draw(glow)
    r = int(w * 0.75)
    cx, cy = w // 2, int(h * 0.66)
    d.ellipse((cx - r, cy - r, cx + r, cy + r), fill=tuple(int(c * 0.42) for c in accent))
    glow = glow.filter(ImageFilter.GaussianBlur(w * 0.22))
    return ImageChops.add(bg, glow)


def rounded(img, radius):
    mask = Image.new("L", img.size, 0)
    ImageDraw.Draw(mask).rounded_rectangle((0, 0, img.size[0] - 1, img.size[1] - 1), radius, fill=255)
    out = img.convert("RGBA")
    out.putalpha(mask)
    return out


def frame(shot_path, device, headline, sub, accent, out_path, bold, regular):
    W, H = SIZES[device]
    canvas = backdrop(W, H, accent).convert("RGBA")
    d = ImageDraw.Draw(canvas)

    # Headline and subhead, centred at the top.
    hsize = int(W * (0.083 if device.startswith("iphone-6") else 0.062))
    hf, sf = font(bold, hsize), font(regular, int(hsize * 0.42))
    y = int(H * 0.055)
    for line in headline.split("\n"):
        tw = d.textlength(line, font=hf)
        d.text(((W - tw) / 2, y), line, font=hf, fill=(250, 246, 240))
        y += int(hsize * 1.08)
    y += int(hsize * 0.25)
    tw = d.textlength(sub, font=sf)
    d.text(((W - tw) / 2, y), sub, font=sf, fill=accent)
    top = y + int(hsize * 0.85)

    # The screenshot in a dark bezel, running off the bottom edge.
    shot = Image.open(shot_path).convert("RGB")
    landscape = shot.width > shot.height
    avail_w = W * (0.9 if landscape else 0.8)
    scale = avail_w / shot.width
    if not landscape:
        scale = min(scale, (H - top + H * 0.08) / shot.height)
    sw, sh = int(shot.width * scale), int(shot.height * scale)
    shot = shot.resize((sw, sh), Image.LANCZOS)
    radius = int(sw * (0.11 if device.startswith("iphone-6") else 0.04))
    bezel = int(sw * 0.022)
    x0 = (W - sw) // 2
    y0 = top if landscape else max(top, H - sh + int(sh * 0.06))
    if landscape:
        y0 = top + max(0, (H - top - sh) // 2 - int(H * 0.02))
    shadow = Image.new("RGBA", canvas.size, (0, 0, 0, 0))
    ImageDraw.Draw(shadow).rounded_rectangle((x0 - bezel, y0 - bezel + 30, x0 + sw + bezel, y0 + sh + bezel + 30),
                                             radius + bezel, fill=(0, 0, 0, 170))
    canvas = Image.alpha_composite(canvas, shadow.filter(ImageFilter.GaussianBlur(40)))
    d = ImageDraw.Draw(canvas)
    d.rounded_rectangle((x0 - bezel, y0 - bezel, x0 + sw + bezel, y0 + sh + bezel), radius + bezel, fill=(30, 29, 33))
    d.rounded_rectangle((x0 - bezel, y0 - bezel, x0 + sw + bezel, y0 + sh + bezel), radius + bezel,
                        outline=(70, 68, 74), width=3)
    canvas.alpha_composite(rounded(shot, radius), (x0, y0))
    canvas.convert("RGB").save(out_path, quality=92, subsampling=0, optimize=True)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("shots")
    ap.add_argument("out")
    ap.add_argument("--font", default="/usr/share/fonts/opentype/inter/InterDisplay-Bold.otf")
    ap.add_argument("--font-regular", default="/usr/share/fonts/opentype/inter/InterDisplay-Medium.otf")
    a = ap.parse_args()
    made = 0
    for i, (device, name, head, sub, accent) in enumerate(SLIDES):
        src = os.path.join(a.shots, device, name + ".png")
        if not os.path.exists(src):
            print("missing", src, file=sys.stderr)
            continue
        os.makedirs(os.path.join(a.out, device), exist_ok=True)
        n = sum(1 for s in SLIDES[:i] if s[0] == device) + 1
        dst = os.path.join(a.out, device, f"{n:02d}-{name.split('-', 1)[1]}.jpg")
        frame(src, device, head, sub, accent, dst, a.font, a.font_regular)
        made += 1
        print(dst)
    print(f"{made} framed")


if __name__ == "__main__":
    main()
