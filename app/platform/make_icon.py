#!/usr/bin/env python3
"""Generate the ZhiYi app icon (pure Python, no external image libraries)."""
import math
import os
import struct
import zlib

MASTER = 512


def clamp(v, lo=0.0, hi=1.0):
    return lo if v < lo else (hi if v > hi else v)


def mix(a, b, t):
    return a + (b - a) * t


def rgb(c, a):
    return (int(clamp(c[0]) * 255), int(clamp(c[1]) * 255), int(clamp(c[2]) * 255),
            int(clamp(a) * 255))


def png_write(path, pixels, w, h):
    raw = bytearray()
    for y in range(h):
        raw.append(0)
        for x in range(w):
            r, g, b, a = pixels[y][x]
            raw.extend((r, g, b, a))
    def chunk(tag, data):
        return struct.pack('>I', len(data)) + tag + data + struct.pack('>I', zlib.crc32(tag + data) & 0xffffffff)
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with open(path, 'wb') as f:
        f.write(b'\x89PNG\r\n\x1a\n')
        f.write(chunk(b'IHDR', struct.pack('>IIBBBBB', w, h, 8, 6, 0, 0, 0)))
        f.write(chunk(b'IDAT', zlib.compress(bytes(raw), 9)))
        f.write(chunk(b'IEND', b''))


def render(size=MASTER, foreground=False):
    rows = []
    cx = cy = 0.5
    orb_r = 0.290
    ring_r = 0.405
    heart_cx, heart_cy = 0.5, 0.51
    heart_s = 0.155
    # deterministic sparkles for legacy background
    sparkles = []
    import random
    rnd = random.Random(20261229)
    for _ in range(34):
        sparkles.append((rnd.random(), rnd.random(), 0.3 + rnd.random() * 0.7))
    for py in range(size):
        row = []
        ny = (py + 0.5) / size * 2 - 1
        for px in range(size):
            nx = (px + 0.5) / size * 2 - 1
            # legacy background gradient (diagonal)
            t = clamp((nx + ny + 2) / 4)
            base = (mix(0.94, 0.78, t), mix(0.976, 0.87, t), mix(0.982, 0.90, t))
            a = 1.0
            # foreground is transparent; only orb / halo / ring / heart are painted
            if not foreground:
                # soft top-left glow
                g = max(0.0, 1 - math.hypot(nx + 0.55, ny + 0.55) / 1.25)
                base = (base[0] + 0.10 * g, base[1] + 0.11 * g, base[2] + 0.12 * g)
                # faint lavender lower-right glow
                g2 = max(0.0, 1 - math.hypot(nx - 0.62, ny - 0.58) / 1.2)
                base = (base[0] + 0.08 * g2, base[1] + 0.05 * g2, base[2] + 0.11 * g2)
                # tiny golden/white sparkles on background
                for sx, sy, sa in sparkles:
                    d = math.hypot(nx - sx * 2 + 1, ny - sy * 2 + 1)
                    if d < 0.012:
                        base = (base[0] + 0.18 * sa, base[1] + 0.17 * sa, base[2] + 0.12 * sa)
            else:
                base = (0.0, 0.0, 0.0)
                a = 0.0

            # outer halo
            d = math.hypot(nx - (cx * 2 - 1), ny - (cy * 2 - 1))
            if foreground and d < 0.62:
                h = max(0.0, 1 - d / 0.62)
                base = (base[0], base[1], base[2])
                a = max(a, 0.34 * h * h)
            elif not foreground and d < 0.55:
                h = max(0.0, 1 - d / 0.55)
                base = (base[0] + 0.16 * h, base[1] + 0.17 * h, base[2] + 0.20 * h)

            # gold ring
            dr = abs(d - ring_r)
            if dr < 0.013:
                k = (1 - dr / 0.013)
                gold = (0.77, 0.64, 0.38)
                if foreground:
                    base = gold
                    a = max(a, 0.78 * k)
                else:
                    base = (mix(base[0], gold[0], k * 0.70), mix(base[1], gold[1], k * 0.70), mix(base[2], gold[2], k * 0.70))

            # pearl orb
            if d < orb_r:
                f = d / orb_r
                # radial pearl colors: white center -> pale cyan edge
                col = (mix(0.995, 0.76, f * f), mix(0.999, 0.90, f * f), mix(0.999, 0.93, f * f))
                # top-left highlight
                hl = max(0.0, 1 - math.hypot(nx + 0.15, ny + 0.19) / 0.27)
                col = (col[0] + 0.02 * hl, col[1] + 0.02 * hl, col[2] + 0.02 * hl)
                # bottom-right lavender shade
                sh = max(0.0, 1 - math.hypot(nx - 0.20, ny - 0.24) / 0.34)
                col = (col[0] - 0.055 * sh, col[1] - 0.035 * sh, col[2] - 0.005 * sh)
                edge = 0.012 / max(orb_r, 0.001)
                if f > 0.955:
                    col = (col[0] * 0.97, col[1] * 0.98, col[2] * 0.985)
                base = col
                a = 1.0
                # gold heart (filled, implicit heart curve) inside orb
                hx = (px / size - heart_cx) / heart_s
                hy = -(py / size - heart_cy) / heart_s
                # standard heart implicit curve
                heart = (hx * hx + hy * hy - 1) ** 3 - hx * hx * hy ** 3
                if heart <= 0:
                    # subtle vertical gradient
                    hk = clamp((hy + 1) / 2)
                    gold = (mix(0.84, 0.67, hk), mix(0.73, 0.55, hk), mix(0.45, 0.30, hk))
                    base = gold
                    a = 1.0
            # round mask for round legacy icons
            row.append(rgb(base, a))
        rows.append(row)
    return rows


def resize(src, sw, sh, dw, dh):
    # simple area-average resampler using center sampling with 2x2 supersamples
    out = []
    for y in range(dh):
        row = []
        for x in range(dw):
            sx = (x + 0.5) * sw / dw
            sy = (y + 0.5) * sh / dh
            ix = int(sx)
            iy = int(sy)
            ix = min(max(ix, 0), sw - 1)
            iy = min(max(iy, 0), sh - 1)
            row.append(src[iy][ix])
        out.append(row)
    return out


def round_mask(pixels, size):
    for y in range(size):
        for x in range(size):
            nx = (x + 0.5) / size * 2 - 1
            ny = (y + 0.5) / size * 2 - 1
            if math.hypot(nx, ny) > 0.985:
                r, g, b, a = pixels[y][x]
                pixels[y][x] = (r, g, b, 0)
    return pixels


if __name__ == '__main__':
    legacy = render(MASTER, foreground=False)
    fg = render(MASTER, foreground=True)
    sizes = {'mdpi': 48, 'hdpi': 72, 'xhdpi': 96, 'xxhdpi': 144, 'xxxhdpi': 192}
    fg_sizes = {'mdpi': 108, 'hdpi': 162, 'xhdpi': 216, 'xxhdpi': 324, 'xxxhdpi': 432}
    res = 'platform/android/res'
    for d, s in sizes.items():
        img = resize(legacy, MASTER, MASTER, s, s)
        png_write(f'{res}/mipmap-{d}/ic_launcher.png', img, s, s)
        png_write(f'{res}/mipmap-{d}/ic_launcher_round.png', round_mask([r[:] for r in img], s), s, s)
    for d, s in fg_sizes.items():
        img = resize(fg, MASTER, MASTER, s, s)
        png_write(f'{res}/mipmap-{d}/ic_launcher_foreground.png', img, s, s)
    os.makedirs('assets', exist_ok=True)
    png_write('assets/app_icon.png', resize(legacy, MASTER, MASTER, 512, 512), 512, 512)
    os.makedirs(f'{res}/mipmap-anydpi-v26', exist_ok=True)
    adaptive = '''<?xml version="1.0" encoding="utf-8"?>
<adaptive-icon xmlns:android="http://schemas.android.com/apk/res/android">
    <background android:drawable="@drawable/ic_launcher_background"/>
    <foreground android:drawable="@mipmap/ic_launcher_foreground"/>
</adaptive-icon>
'''
    for name in ['ic_launcher.xml', 'ic_launcher_round.xml']:
        open(f'{res}/mipmap-anydpi-v26/{name}', 'w').write(adaptive)
    os.makedirs(f'{res}/drawable', exist_ok=True)
    open(f'{res}/drawable/ic_launcher_background.xml', 'w').write('''<?xml version="1.0" encoding="utf-8"?>
<shape xmlns:android="http://schemas.android.com/apk/res/android" android:shape="rectangle">
    <gradient android:startColor="#F1F9FA" android:endColor="#C9DDE3" android:angle="135"/>
</shape>
''')
    print('icons generated')
