"""Shared cassette geometry for the skin guide and import scripts (mirrors CassetteGeometry.swift)."""
from PIL import Image, ImageDraw

PX_PER_MM = 20
W_MM, H_MM = 100.4, 63.8
HUB_Y = 27.6
HUB_SPACING = 42.5
HUBS = [(W_MM / 2 - HUB_SPACING / 2, HUB_Y), (W_MM / 2 + HUB_SPACING / 2, HUB_Y)]
WINDOW_RECT = (25.0, 20.6, 75.4, 34.6)  # x0, y0, x1, y1
WINDOW_RADIUS = 7.0
HUB_HOLE_R = 8.4
LABEL_RECT = (9.0, 4.4, 91.4, 45.8)
SCREWS = [(4.5, 4.6), (W_MM - 4.5, 4.6), (4.5, H_MM - 5.2), (W_MM - 4.5, H_MM - 5.2), (W_MM / 2, H_MM - 7.0)]
TRAPEZOID = [(17.5, 49.2), (W_MM - 17.5, 49.2), (W_MM - 12.4, H_MM), (12.4, H_MM)]

SHELL_SIZE = (round(W_MM * PX_PER_MM), round(H_MM * PX_PER_MM))
LABEL_SIZE = (round((LABEL_RECT[2] - LABEL_RECT[0]) * PX_PER_MM), round((LABEL_RECT[3] - LABEL_RECT[1]) * PX_PER_MM))


def px(v):
    return round(v * PX_PER_MM)


def window_mask(size, origin_mm=(0.0, 0.0), scale=PX_PER_MM, grow_mm=0.0):
    """L-mode mask (255 = window) for an image whose top-left sits at origin_mm."""
    m = Image.new("L", size, 0)
    d = ImageDraw.Draw(m)
    ox, oy = origin_mm
    x0, y0, x1, y1 = WINDOW_RECT
    g = grow_mm
    d.rounded_rectangle([(x0 - ox - g) * scale, (y0 - oy - g) * scale, (x1 - ox + g) * scale, (y1 - oy + g) * scale],
                        radius=(WINDOW_RADIUS + g) * scale, fill=255)
    for hx, hy in HUBS:
        r = HUB_HOLE_R + g
        d.ellipse([(hx - ox - r) * scale, (hy - oy - r) * scale, (hx - ox + r) * scale, (hy - oy + r) * scale], fill=255)
    return m
