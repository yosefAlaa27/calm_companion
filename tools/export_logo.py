"""Reproducible Mizan 360 Logo Exporter (1024x1024 PNGs, zero external deps).

Generates:
  - assets/icon/icon.png            (full icon with background)
  - assets/icon/icon_foreground.png (artwork inside central 66% safe zone)
  - assets/icon/icon_background.png (dark violet gradient background)
  - assets/icon/icon_monochrome.png (white-on-transparent for Android 13+ themed icons)
"""

import math
import os
import struct
import zlib

SIZE = 1024
OUT_DIR = os.path.join(os.path.dirname(os.path.dirname(__file__)), "assets", "icon")


def clamp(v, lo=0.0, hi=1.0):
    return lo if v < lo else (hi if v > hi else v)


def smoothstep(edge0, edge1, x):
    t = clamp((x - edge0) / (edge1 - edge0))
    return t * t * (3.0 - 2.0 * t)


def sd_segment(px, py, ax, ay, bx, by):
    pax, pay = px - ax, py - ay
    bax, bay = bx - ax, by - ay
    denom = bax * bax + bay * bay
    h = clamp((pax * bax + pay * bay) / denom) if denom > 1e-9 else 0.0
    dx, dy = pax - bax * h, pay - bay * h
    return math.hypot(dx, dy)


def sd_arc(px, py, cx, cy, radius, start_angle, sweep_angle):
    dx, dy = px - cx, py - cy
    dist_ring = abs(math.hypot(dx, dy) - radius)
    angle = math.atan2(dy, dx)
    # Normalize angle relative to start_angle into [0, 2*pi)
    rel = (angle - start_angle) % (2.0 * math.pi)
    if rel <= sweep_angle:
        return dist_ring
    # Distance to nearest arc endpoint
    ax = cx + radius * math.cos(start_angle)
    ay = cy + radius * math.sin(start_angle)
    bx = cx + radius * math.cos(start_angle + sweep_angle)
    by = cy + radius * math.sin(start_angle + sweep_angle)
    return min(math.hypot(px - ax, py - ay), math.hypot(px - bx, py - by))


def sd_bowl(px, py, top_cx, top_cy, half_w, depth):
    # Approximate filled bowl-shaped pan: flat top, rounded bottom
    if py < top_cy:
        # Above top edge
        if abs(px - top_cx) <= half_w:
            return top_cy - py
        return math.hypot(abs(px - top_cx) - half_w, top_cy - py)
    if py > top_cy + depth:
        return math.hypot(max(0.0, abs(px - top_cx) - half_w * 0.45), py - (top_cy + depth))
    # Inside vertical span [top_cy, top_cy + depth]
    t = (py - top_cy) / max(depth, 1e-6)
    w_at_y = half_w * math.sqrt(max(0.0, 1.0 - t * t))
    return abs(px - top_cx) - w_at_y if abs(px - top_cx) > w_at_y else -(w_at_y - abs(px - top_cx))


def logo_alpha(px, py, scale_factor):
    """Returns coverage [0..1] of the MizanLogo artwork centered at (SIZE/2, SIZE/2)."""
    cx = SIZE * 0.5
    cy = SIZE * 0.5
    s = SIZE * scale_factor

    # 1. Open 360 ring
    d_ring = sd_arc(px, py, cx, cy, s * 0.44, -math.pi * 0.35, math.pi * 1.70) - (s * 0.0425)

    # 2. Central pillar + base
    top_px, top_py = cx, cy - s * 0.16
    base_y = cy + s * 0.25
    d_pillar = sd_segment(px, py, top_px, top_py, cx, base_y) - (s * 0.0375)
    d_base = sd_segment(px, py, cx - s * 0.14, base_y, cx + s * 0.14, base_y) - (s * 0.0375)

    # 3. Tilted beam
    tilt = -0.14
    half_b = s * 0.27
    lx = top_px - half_b * math.cos(tilt)
    ly = top_py - half_b * math.sin(tilt)
    rx = top_px + half_b * math.cos(tilt)
    ry = top_py + half_b * math.sin(tilt)
    d_beam = sd_segment(px, py, lx, ly, rx, ry) - (s * 0.035)
    d_pivot = math.hypot(px - top_px, py - top_py) - (s * 0.055)

    # 4. Cords + bowls
    pan_half_w = s * 0.115
    pan_depth = s * 0.095
    cord_r = s * 0.018

    l_pan_y = ly + s * 0.16
    r_pan_y = ry + s * 0.16

    d_lc1 = sd_segment(px, py, lx, ly, lx - pan_half_w * 0.72, l_pan_y) - cord_r
    d_lc2 = sd_segment(px, py, lx, ly, lx + pan_half_w * 0.72, l_pan_y) - cord_r
    d_rc1 = sd_segment(px, py, rx, ry, rx - pan_half_w * 0.72, r_pan_y) - cord_r
    d_rc2 = sd_segment(px, py, rx, ry, rx + pan_half_w * 0.72, r_pan_y) - cord_r

    d_lbowl = sd_bowl(px, py, lx, l_pan_y, pan_half_w, pan_depth)
    d_rbowl = sd_bowl(px, py, rx, r_pan_y, pan_half_w, pan_depth)

    d = min(d_ring, d_pillar, d_base, d_beam, d_pivot, d_lc1, d_lc2, d_rc1, d_rc2, d_lbowl, d_rbowl)
    return 1.0 - smoothstep(-1.2, 1.2, d)


def write_png(path, rows):
    def chunk(tag, data):
        return (
            struct.pack("!I", len(data))
            + tag
            + data
            + struct.pack("!I", zlib.crc32(tag + data) & 0xFFFFFFFF)
        )

    raw = b"".join(b"\x00" + bytes(r) for r in rows)
    ihdr = struct.pack("!IIBBBBB", SIZE, SIZE, 8, 6, 0, 0, 0)
    idat = zlib.compress(raw, 6)
    png = b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", ihdr) + chunk(b"IDAT", idat) + chunk(b"IEND", b"")
    with open(path, "wb") as f:
        f.write(png)


def lerp(a, b, t):
    return int(round(a + (b - a) * t))


def render_all():
    os.makedirs(OUT_DIR, exist_ok=True)
    # Colors: Mizan default dark bg (#0F131A -> #1B2330), primary #8C82F0 -> accent #4DC48B
    bg_tl = (15, 19, 26)
    bg_br = (29, 36, 56)
    fg_tl = (140, 130, 240)
    fg_br = (77, 196, 139)

    rows_icon = []
    rows_fg = []
    rows_bg = []
    rows_mono = []

    for y in range(SIZE):
        r_icon = bytearray(SIZE * 4)
        r_fg = bytearray(SIZE * 4)
        r_bg = bytearray(SIZE * 4)
        r_mono = bytearray(SIZE * 4)
        ty = y / (SIZE - 1)
        for x in range(SIZE):
            tx = x / (SIZE - 1)
            t = (tx + ty) * 0.5

            br = lerp(bg_tl[0], bg_br[0], t)
            bg_c = lerp(bg_tl[1], bg_br[1], t)
            bb = lerp(bg_tl[2], bg_br[2], t)

            fr = lerp(fg_tl[0], fg_br[0], t)
            fg_c = lerp(fg_tl[1], fg_br[1], t)
            fb = lerp(fg_tl[2], fg_br[2], t)

            idx = x * 4

            # Background PNG
            r_bg[idx] = br
            r_bg[idx + 1] = bg_c
            r_bg[idx + 2] = bb
            r_bg[idx + 3] = 255

            # Full icon (scale 0.80)
            a_full = logo_alpha(x + 0.5, y + 0.5, 0.80)
            r_icon[idx] = lerp(br, fr, a_full)
            r_icon[idx + 1] = lerp(bg_c, fg_c, a_full)
            r_icon[idx + 2] = lerp(bb, fb, a_full)
            r_icon[idx + 3] = 255

            # Adaptive foreground & monochrome (inside central 66% safe zone -> scale 0.62)
            a_safe = logo_alpha(x + 0.5, y + 0.5, 0.62)
            a_byte = int(round(a_safe * 255))

            r_fg[idx] = fr
            r_fg[idx + 1] = fg_c
            r_fg[idx + 2] = fb
            r_fg[idx + 3] = a_byte

            r_mono[idx] = 255
            r_mono[idx + 1] = 255
            r_mono[idx + 2] = 255
            r_mono[idx + 3] = a_byte

        rows_icon.append(r_icon)
        rows_fg.append(r_fg)
        rows_bg.append(r_bg)
        rows_mono.append(r_mono)

    write_png(os.path.join(OUT_DIR, "icon.png"), rows_icon)
    write_png(os.path.join(OUT_DIR, "icon_foreground.png"), rows_fg)
    write_png(os.path.join(OUT_DIR, "icon_background.png"), rows_bg)
    write_png(os.path.join(OUT_DIR, "icon_monochrome.png"), rows_mono)
    print("Exported 4 1024x1024 logo PNGs to", OUT_DIR)


if __name__ == "__main__":
    render_all()
