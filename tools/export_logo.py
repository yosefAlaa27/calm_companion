"""Reproducible Mizan 360 Logo Exporter (1024x1024 + Android/iOS variants).

Supports:
  python tools/export_logo.py                  -> default purple icon + adaptive/mono PNGs
  python tools/export_logo.py --all-variants   -> generates all 8 theme icon variants
                                                  for Android mipmaps/adaptive & iOS alternate icons
"""

import argparse
import math
import os
import struct
import zlib

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT_DIR = os.path.join(ROOT, "assets", "icon")
ANDROID_RES = os.path.join(ROOT, "android", "app", "src", "main", "res")
IOS_APPICON_DIR = os.path.join(ROOT, "ios", "Runner", "Assets.xcassets")

VARIANTS = {
    "mizan": ("#3B0764", "#6200EA", "#B388FF"),
    "blue": ("#1E3A8A", "#155EEF", "#53B1FD"),
    "indigo": ("#312E81", "#3B28CC", "#8B93FF"),
    "teal": ("#115E59", "#0D7A72", "#2CE6D3"),
    "orange": ("#9A3412", "#D9480F", "#FF922B"),
    "red": ("#991B1B", "#D91E18", "#FF6B6B"),
    "silverGray": ("#1E293B", "#475569", "#94A3B8"),
    "brown": ("#451A03", "#8C3B00", "#F59E0B"),
    "auroraViolet": ("#5B21B6", "#9333EA", "#E879F9"),
    "sunsetCoral": ("#BE123C", "#F43F5E", "#FB923C"),
    "oceanCyan": ("#0E7490", "#06B6D4", "#67E8F9"),
    "royalGold": ("#78350F", "#D97706", "#FBBF24"),
    "midnightObsidian": ("#09090B", "#18181B", "#52525B"),
    "deepCosmos": ("#0F172A", "#1E1B4B", "#4338CA"),
    "crimsonNight": ("#1F0910", "#881337", "#E11D48"),
    "berryMagenta": ("#831843", "#DB2777", "#F472B6"),
}

MIPMAP_SIZES = {
    "mdpi": 48,
    "hdpi": 72,
    "xhdpi": 96,
    "xxhdpi": 144,
    "xxxhdpi": 192,
}

ADAPTIVE_SIZES = {
    "mdpi": 108,
    "hdpi": 162,
    "xhdpi": 216,
    "xxhdpi": 324,
    "xxxhdpi": 432,
}


def hex_to_rgb(h):
    h = h.lstrip("#")
    return int(h[0:2], 16), int(h[2:4], 16), int(h[4:6], 16)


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


def venn_alpha(px, py, size, scale_factor):
    cx = size * 0.5
    cy = size * 0.52
    s = size * scale_factor

    r = s * 0.255
    stroke_half = s * 0.017
    offset_r = s * 0.145

    centers = [
        (cx, cy - offset_r),
        (cx - offset_r * 0.866, cy + offset_r * 0.5),
        (cx + offset_r * 0.866, cy + offset_r * 0.5),
    ]

    fill_a = 0.0
    ring_d = 1e9
    for ccx, ccy in centers:
        dist = math.hypot(px - ccx, py - ccy)
        inside = 1.0 - smoothstep(-1.2, 1.2, dist - r)
        c_fill = 0.30 * inside
        fill_a = fill_a + c_fill * (1.0 - fill_a)
        ring_d = min(ring_d, abs(dist - r) - stroke_half)

    ring_a = 1.0 - smoothstep(-1.2, 1.2, ring_d)

    c1x, c1y = cx - s * 0.085, cy + s * 0.005
    c2x, c2y = cx - s * 0.015, cy + s * 0.075
    c3x, c3y = cx + s * 0.105, cy - s * 0.065
    d_check = min(
        sd_segment(px, py, c1x, c1y, c2x, c2y),
        sd_segment(px, py, c2x, c2y, c3x, c3y),
    ) - (s * 0.032)
    check_a = 1.0 - smoothstep(-1.2, 1.2, d_check)

    return clamp(max(fill_a, ring_a, check_a))


def write_png(path, size, rows):
    os.makedirs(os.path.dirname(path), exist_ok=True)

    def chunk(tag, data):
        return (
            struct.pack("!I", len(data))
            + tag
            + data
            + struct.pack("!I", zlib.crc32(tag + data) & 0xFFFFFFFF)
        )

    raw = b"".join(b"\x00" + bytes(r) for r in rows)
    ihdr = struct.pack("!IIBBBBB", size, size, 8, 6, 0, 0, 0)
    idat = zlib.compress(raw, 6)
    png = b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", ihdr) + chunk(b"IDAT", idat) + chunk(b"IEND", b"")
    with open(path, "wb") as f:
        f.write(png)


def lerp(a, b, t):
    return int(round(a + (b - a) * t))


def grad3(c0, c1, c2, t):
    if t < 0.5:
        u = t * 2.0
        return lerp(c0[0], c1[0], u), lerp(c0[1], c1[1], u), lerp(c0[2], c1[2], u)
    u = (t - 0.5) * 2.0
    return lerp(c1[0], c2[0], u), lerp(c1[1], c2[1], u), lerp(c1[2], c2[2], u)


def render_icon_png(path, size, colors, safe_zone=False, bg_only=False):
    c0, c1, c2 = [hex_to_rgb(c) for c in colors]
    top = (0xFF, 0xFF, 0xFF)
    bot = (0xD1, 0xD5, 0xDB)
    rows = []
    scale = 0.62 if safe_zone else 0.84

    for y in range(size):
        row = bytearray(size * 4)
        ty = y / max(1, size - 1)
        fr, fg_c, fb = lerp(top[0], bot[0], ty), lerp(top[1], bot[1], ty), lerp(top[2], bot[2], ty)
        for x in range(size):
            tx = x / max(1, size - 1)
            t = (tx + ty) * 0.5
            br, bg_c, bb = grad3(c0, c1, c2, t)
            idx = x * 4
            if bg_only:
                row[idx], row[idx + 1], row[idx + 2], row[idx + 3] = br, bg_c, bb, 255
            else:
                a = venn_alpha(x + 0.5, y + 0.5, size, scale)
                row[idx] = lerp(br, fr, a)
                row[idx + 1] = lerp(bg_c, fg_c, a)
                row[idx + 2] = lerp(bb, fb, a)
                row[idx + 3] = 255
        rows.append(row)
    write_png(path, size, rows)


def render_fg_mono(size, fg_path, mono_path):
    top = (0xFF, 0xFF, 0xFF)
    bot = (0xD1, 0xD5, 0xDB)
    rows_fg = []
    rows_mono = []
    for y in range(size):
        r_fg = bytearray(size * 4)
        r_mono = bytearray(size * 4)
        ty = y / max(1, size - 1)
        fr, fg_c, fb = lerp(top[0], bot[0], ty), lerp(top[1], bot[1], ty), lerp(top[2], bot[2], ty)
        for x in range(size):
            a = int(round(venn_alpha(x + 0.5, y + 0.5, size, 0.62) * 255))
            idx = x * 4
            r_fg[idx], r_fg[idx + 1], r_fg[idx + 2], r_fg[idx + 3] = fr, fg_c, fb, a
            r_mono[idx], r_mono[idx + 1], r_mono[idx + 2], r_mono[idx + 3] = 255, 255, 255, a
        rows_fg.append(r_fg)
        rows_mono.append(r_mono)
    write_png(fg_path, size, rows_fg)
    write_png(mono_path, size, rows_mono)


def export_default():
    os.makedirs(OUT_DIR, exist_ok=True)
    colors = VARIANTS["mizan"]
    render_icon_png(os.path.join(OUT_DIR, "icon.png"), 1024, colors, safe_zone=False, bg_only=False)
    render_icon_png(os.path.join(OUT_DIR, "icon_background.png"), 1024, colors, bg_only=True)
    render_fg_mono(
        1024,
        os.path.join(OUT_DIR, "icon_foreground.png"),
        os.path.join(OUT_DIR, "icon_monochrome.png"),
    )
    print("Exported default 1024x1024 Venn PNGs to", OUT_DIR)


def export_all_variants():
    export_default()
    anydpi_dir = os.path.join(ANDROID_RES, "mipmap-anydpi-v26")
    os.makedirs(anydpi_dir, exist_ok=True)

    for variant, colors in VARIANTS.items():
        v_key = variant.lower()
        # Android mipmaps
        for density, px in MIPMAP_SIZES.items():
            render_icon_png(
                os.path.join(ANDROID_RES, f"mipmap-{density}", f"ic_launcher_{v_key}.png"),
                px,
                colors,
                safe_zone=False,
                bg_only=False,
            )
        # Android adaptive backgrounds
        for density, px in ADAPTIVE_SIZES.items():
            render_icon_png(
                os.path.join(ANDROID_RES, f"drawable-{density}", f"ic_launcher_bg_{v_key}.png"),
                px,
                colors,
                bg_only=True,
            )
        # Adaptive XML for variant
        xml = f"""<?xml version="1.0" encoding="utf-8"?>
<adaptive-icon xmlns:android="http://schemas.android.com/apk/res/android">
  <background android:drawable="@drawable/ic_launcher_bg_{v_key}"/>
  <foreground android:drawable="@drawable/ic_launcher_foreground"/>
  <monochrome android:drawable="@drawable/ic_launcher_monochrome"/>
</adaptive-icon>
"""
        with open(os.path.join(anydpi_dir, f"ic_launcher_{v_key}.xml"), "w", encoding="utf-8") as f:
            f.write(xml)

        # iOS alternate icon PNGs (120px @2x and 180px @3x in Runner bundle)
        ios_alt_dir = os.path.join(ROOT, "ios", "Runner")
        render_icon_png(
            os.path.join(ios_alt_dir, f"AppIcon-{variant}@2x.png"),
            120,
            colors,
            safe_zone=False,
            bg_only=False,
        )
        render_icon_png(
            os.path.join(ios_alt_dir, f"AppIcon-{variant}@3x.png"),
            180,
            colors,
            safe_zone=False,
            bg_only=False,
        )
        print(f"Exported variant: {variant}")


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("--all-variants", action="store_true")
    args = parser.parse_args()
    if args.all_variants:
        export_all_variants()
    else:
        export_default()
