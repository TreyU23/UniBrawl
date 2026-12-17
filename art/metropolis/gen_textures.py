"""Generates every image texture used by the Metropolis concept scene.

Run with Blender's bundled Python (it ships numpy):

    blender -b --factory-startup -P gen_textures.py

Everything is procedural + seeded, so the PNGs in ./textures are reproducible. All textures are
<= 1024x1024 (Roblox downsizes anything larger) and the tiling ones wrap seamlessly.

Colour maps are sRGB. *_emit maps are sRGB colour that is multiplied by an emission strength in
the shader. *_mask maps are linear greyscale (white = glass / glossy).
"""
import os
import struct
import sys
import zlib

import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.join(HERE, "textures")
os.makedirs(OUT, exist_ok=True)

N = 1024


# ----------------------------------------------------------------------------- PNG writer
def write_png(name, arr):
    """arr: float 0..1, shape (H,W), (H,W,3) or (H,W,4). Row 0 = top of the image."""
    a = np.clip(np.asarray(arr, dtype=np.float64), 0.0, 1.0)
    a = (a * 255.0 + 0.5).astype(np.uint8)
    if a.ndim == 2:
        a = np.repeat(a[:, :, None], 3, axis=2)
    h, w, c = a.shape
    assert c in (3, 4), c
    color_type = 2 if c == 3 else 6
    raw = np.concatenate([np.zeros((h, 1), np.uint8), a.reshape(h, w * c)], axis=1).tobytes()

    def chunk(tag, data):
        body = tag + data
        return struct.pack(">I", len(data)) + body + struct.pack(">I", zlib.crc32(body) & 0xFFFFFFFF)

    png = b"\x89PNG\r\n\x1a\n"
    png += chunk(b"IHDR", struct.pack(">IIBBBBB", w, h, 8, color_type, 0, 0, 0))
    png += chunk(b"IDAT", zlib.compress(raw, 6))
    png += chunk(b"IEND", b"")
    path = os.path.join(OUT, name)
    with open(path, "wb") as f:
        f.write(png)
    print("wrote", name, (w, h), "%.0f KB" % (len(png) / 1024))


# ----------------------------------------------------------------------------- noise helpers
def fnoise(n, beta=2.0, seed=0, shape=None):
    """Tileable 1/f^beta noise, ~0..1 (mean 0.5)."""
    rng = np.random.default_rng(seed)
    h, w = shape if shape else (n, n)
    f = rng.standard_normal((h, w))
    F = np.fft.fft2(f)
    fy = np.fft.fftfreq(h)[:, None]
    fx = np.fft.fftfreq(w)[None, :]
    r = np.sqrt(fx * fx + fy * fy)
    r[0, 0] = 1.0
    F = F / r ** (beta / 2.0)
    F[0, 0] = 0
    a = np.real(np.fft.ifft2(F))
    a = (a - a.mean()) / (a.std() + 1e-9)
    return np.clip(0.5 + a * 0.18, 0, 1)


def blur(a, sigma):
    h, w = a.shape[:2]
    fy = np.fft.fftfreq(h)[:, None]
    fx = np.fft.fftfreq(w)[None, :]
    g = np.exp(-2.0 * (np.pi ** 2) * (sigma ** 2) * (fx * fx + fy * fy))
    if a.ndim == 2:
        return np.real(np.fft.ifft2(np.fft.fft2(a) * g))
    return np.stack([np.real(np.fft.ifft2(np.fft.fft2(a[:, :, i]) * g)) for i in range(a.shape[2])], axis=2)


def rgb(hexv):
    return np.array([(hexv >> 16) & 255, (hexv >> 8) & 255, hexv & 255], dtype=np.float64) / 255.0


def mix(a, b, t):
    t = np.asarray(t)
    if t.ndim == 2:
        t = t[:, :, None]
    return a * (1.0 - t) + b * t


def full(color, h=N, w=N):
    return np.ones((h, w, 3)) * np.asarray(color)[None, None, :]


def grid(h=N, w=N):
    y, x = np.mgrid[0:h, 0:w]
    return y.astype(np.float64), x.astype(np.float64)


# ----------------------------------------------------------------------------- ground textures
def tex_asphalt():
    base = full(rgb(0x3A3D44))
    patch = fnoise(N, 2.4, 1)
    fine = fnoise(N, 0.6, 2)
    col = mix(base * 0.8, base * 1.35, patch)
    col *= (0.88 + 0.24 * fine)[:, :, None]
    rng = np.random.default_rng(3)
    speck = rng.random((N, N))
    light = (speck > 0.985).astype(np.float64)
    dark = (speck < 0.012).astype(np.float64)
    col = col + blur(light, 0.7)[:, :, None] * 1.6 * np.array([0.55, 0.55, 0.6])
    col = col - blur(dark, 0.7)[:, :, None] * 1.4 * 0.2
    # tyre-wear style long smudges
    smear = fnoise(N, 3.0, 4, shape=(N, N))
    smear = blur(smear, 0.0)
    col *= (0.93 + 0.14 * smear)[:, :, None]
    write_png("asphalt.png", col)
    # paint wear mask: white = paint present
    w = fnoise(N, 1.6, 5)
    s = np.random.default_rng(6).random((N, N))
    wear = np.clip((w - 0.30) * 5.0, 0, 1) * (1.0 - (s > 0.965) * 0.9)
    wear = 0.25 + 0.75 * np.clip(wear, 0, 1)
    write_png("paint_wear.png", wear)


def tex_sidewalk():
    y, x = grid()
    slab = 128
    base = full(rgb(0xA19C92))
    tone = np.random.default_rng(7).random((8, 8))
    tone_img = np.kron(tone, np.ones((slab, slab)))
    col = base * (0.90 + 0.16 * tone_img)[:, :, None]
    col *= (0.86 + 0.28 * fnoise(N, 2.2, 8))[:, :, None]
    col *= (0.95 + 0.1 * fnoise(N, 0.5, 9))[:, :, None]
    joint = ((x % slab) < 3) | ((y % slab) < 3)
    joint_soft = blur(joint.astype(np.float64), 1.0)
    col = mix(col, col * 0.45, np.clip(joint_soft * 1.5, 0, 1))
    # gum / stains
    st = fnoise(N, 3.0, 10)
    col *= (1.0 - 0.18 * np.clip((st - 0.55) * 4, 0, 1))[:, :, None]
    write_png("sidewalk.png", col)


def tex_concrete():
    base = full(rgb(0x9A9DA0))
    col = base * (0.84 + 0.3 * fnoise(N, 2.6, 11))[:, :, None]
    col *= (0.92 + 0.16 * fnoise(N, 0.7, 12))[:, :, None]
    pits = (np.random.default_rng(13).random((N, N)) > 0.992).astype(np.float64)
    col -= blur(pits, 1.2)[:, :, None] * 1.3 * 0.25
    # vertical rain streaks
    streak = np.random.default_rng(14).random(N)
    streak = np.convolve(np.tile(streak, 3), np.ones(9) / 9, mode="same")[N : 2 * N]
    col *= (0.94 + 0.12 * streak[None, :])[:, :, None]
    write_png("concrete.png", col)


def tex_grass():
    base = full(rgb(0x4E8A2E))
    a = fnoise(N, 2.0, 15)
    b = fnoise(N, 0.4, 16)
    col = mix(base * 0.72, base * 1.25, a)
    col *= (0.82 + 0.36 * b)[:, :, None]
    blades = np.random.default_rng(17).random((N, N)) > 0.96
    col = mix(col, rgb(0xA8D060), blur(blades.astype(np.float64), 0.6) * 1.2)
    # worn dirt paths are drawn as geometry; add faint clover patches
    clov = fnoise(N, 2.8, 18)
    col = mix(col, rgb(0x3B7A3A), np.clip((clov - 0.6) * 3, 0, 0.5))
    write_png("grass.png", col)


def tex_foliage():
    n = 512
    a = fnoise(n, 2.2, 19)
    b = fnoise(n, 0.5, 20)
    base = full(rgb(0x3F7D2C), n, n)
    col = mix(base * 0.65, base * 1.5, a)
    col *= (0.8 + 0.4 * b)[:, :, None]
    sp = np.random.default_rng(21).random((n, n)) > 0.985
    col = mix(col, rgb(0xE9B84A), blur(sp.astype(np.float64), 1.0) * 2.0)  # autumn leaf flecks
    write_png("foliage.png", col)


def tex_wood():
    n = 512
    y, x = grid(n, n)
    plank = 64
    pid = (y // plank).astype(int)
    rng = np.random.default_rng(22)
    ptone = rng.random(n // plank + 1)
    base = rgb(0xA8794A)
    grain_n = fnoise(n, 1.8, 23, shape=(n, n))
    stretched = np.repeat(blur(fnoise(n, 1.5, 24), 0)[:1, :], n, axis=0)  # row noise -> long grain
    grain = np.sin((y * 0.55 + grain_n * 24 + stretched * 12)) * 0.5 + 0.5
    col = base[None, None, :] * (0.72 + 0.4 * ptone[pid][:, :, None])
    col *= (0.82 + 0.3 * grain)[:, :, None]
    gap = (y % plank) < 3
    col = mix(col, col * 0.35, blur(gap.astype(np.float64), 0.8))
    nails = ((y % plank - 32) ** 2 + ((x % 128) - 12) ** 2) < 9
    col = mix(col, rgb(0x2B2B2B), nails.astype(np.float64) * 0.8)
    write_png("wood_crate.png", col)


def tex_hazard():
    n = 512
    y, x = grid(n, n)
    stripe = (((x + y) // 64) % 2).astype(np.float64)
    col = mix(full(rgb(0xF2C318), n, n), full(rgb(0x1E1E20), n, n), stripe)
    col *= (0.85 + 0.25 * fnoise(n, 2.0, 25))[:, :, None]
    sc = np.random.default_rng(26).random((n, n)) > 0.985
    col = mix(col, rgb(0x777777), blur(sc.astype(np.float64), 1.2) * 1.6)
    write_png("hazard_stripes.png", col)


def tex_awning(name, c1, c2, seed):
    n = 512
    y, x = grid(n, n)
    stripe = ((x // 64) % 2).astype(np.float64)
    col = mix(full(rgb(c1), n, n), full(rgb(c2), n, n), stripe)
    weave = 0.93 + 0.07 * np.sin(y * 1.2) * np.sin(x * 1.2)
    col *= (weave * (0.88 + 0.2 * fnoise(n, 2.0, seed)))[:, :, None]
    write_png(name, col)


def tex_container(name, hexc, seed):
    n = 512
    y, x = grid(n, n)
    rib = np.sin(x * (2 * np.pi / 16.0)) * 0.5 + 0.5
    base = rgb(hexc)
    col = base[None, None, :] * (0.78 + 0.34 * rib)[:, :, None]
    rust = fnoise(n, 2.6, seed)
    col = mix(col, rgb(0x7A3B1E), np.clip((rust - 0.58) * 3.0, 0, 0.7))
    col *= (0.86 + 0.24 * fnoise(n, 0.8, seed + 1))[:, :, None]
    # door panel seams + edge frame
    frame = (x < 10) | (x > n - 11) | (y < 12) | (y > n - 13)
    col = mix(col, col * 0.55, blur(frame.astype(np.float64), 1.0))
    write_png(name, col)


def tex_steel():
    base = full(rgb(0x8E959C))
    y, x = grid()
    brushed = np.tile(fnoise(N, 1.0, 30)[:1, :], (N, 1))
    col = base * (0.78 + 0.35 * brushed)[:, :, None]
    col *= (0.9 + 0.2 * fnoise(N, 2.4, 31))[:, :, None]
    write_png("steel.png", col)


def tex_gold():
    y, x = grid()
    brushed = np.tile(fnoise(N, 1.0, 32)[:1, :], (N, 1))
    col = full(rgb(0xD9A441)) * (0.8 + 0.3 * brushed)[:, :, None]
    col *= (0.88 + 0.22 * fnoise(N, 2.4, 33))[:, :, None]
    write_png("gold_brushed.png", col)


# ----------------------------------------------------------------------------- facades
CELL = 128  # px per bay/floor cell; 8 x 8 cells per 1024 tile => tile = 25.6 x 32 studs


def _facade_common(style, seed):
    """Returns color, emit, mask (all HxWx3 / HxW). Cell grid 8x8, window openings per style."""
    rng = np.random.default_rng(seed)
    col = np.zeros((N, N, 3))
    emit = np.zeros((N, N, 3))
    mask = np.zeros((N, N))
    if style == "stone":
        wall = rgb(0xD2BC92)
        pier = rgb(0xE2D0A8)
        trim = rgb(0xF0E2BC)
        glass_a, glass_b = rgb(0x1E2C40), rgb(0x56718F)
        lit_prob = 0.42
        pier_w = 20
        win = (32, 98, 22, 104)
    elif style == "glass":
        wall = rgb(0x30475E)
        pier = rgb(0x8FA2B3)
        trim = rgb(0xB4C4D2)
        glass_a, glass_b = rgb(0x143850), rgb(0x5FA3BE)
        lit_prob = 0.5
        pier_w = 5
        win = (7, 121, 6, 100)  # almost full-panel glass, dark spandrel below
    else:  # brick
        wall = rgb(0x9C4F3A)
        pier = rgb(0x8A4231)
        trim = rgb(0xE8DCCB)
        glass_a, glass_b = rgb(0x242C3A), rgb(0x5A6A7E)
        lit_prob = 0.45
        pier_w = 14
        win = (30, 98, 26, 104)
    x0, x1, y0, y1 = win
    base = full(wall)
    if style == "brick":
        y, x = grid()
        bh, bw = 16, 48
        row = (y // bh).astype(int)
        xs = x + (row % 2) * (bw / 2)
        bid_x = (xs // bw).astype(int)
        bid = (row * 31 + bid_x * 17) % 64
        tone = np.random.default_rng(seed + 1).random(64)[bid]
        base = wall[None, None, :] * (0.78 + 0.4 * tone)[:, :, None]
        mortar = ((y % bh) < 2) | ((xs % bw) < 2)
        base = mix(base, rgb(0xC8BBA8), blur(mortar.astype(np.float64), 0.6))
    base *= (0.86 + 0.28 * fnoise(N, 2.4, seed + 2))[:, :, None]
    col[:] = base
    # per-cell windows
    for r in range(8):
        for c in range(8):
            oy, ox = r * CELL, c * CELL
            # piers (left/right edge strips of each cell)
            if style != "glass":
                col[oy : oy + CELL, ox : ox + pier_w] = pier * (0.95 + 0.05 * rng.random())
                col[oy : oy + CELL, ox + CELL - pier_w : ox + CELL] = pier * (0.95 + 0.05 * rng.random())
                # shadow line beside the pier
                col[oy : oy + CELL, ox + pier_w : ox + pier_w + 2] *= 0.7
                col[oy : oy + CELL, ox + CELL - pier_w - 2 : ox + CELL - pier_w] *= 0.7
            else:
                col[oy : oy + CELL, ox : ox + pier_w] = pier
                col[oy : oy + CELL, ox + CELL - pier_w : ox + CELL] = pier
            # window rect
            wy0, wy1, wx0, wx1 = oy + y0, oy + y1, ox + x0, ox + x1
            wy0, wy1 = oy + win[2], oy + win[3]
            wx0, wx1 = ox + win[0], ox + win[1]
            h = wy1 - wy0
            w = wx1 - wx0
            gy, gx = np.mgrid[0:h, 0:w]
            t = np.clip((gx / w) * 0.55 + (1 - gy / h) * 0.45, 0, 1)  # sky reflection gradient
            tint = 0.85 + 0.3 * rng.random()
            g = mix(glass_a[None, None, :] * np.ones((h, w, 1)), glass_b[None, None, :] * np.ones((h, w, 1)), (t ** 1.6) * 0.8 * tint)
            # frame shadow inside opening
            g[:3, :] *= 0.5
            g[:, :3] *= 0.65
            # mullions
            mull = max(2, w // 40)
            cx = w // 2
            g[:, cx - mull // 2 : cx + (mull + 1) // 2] = trim * 0.55
            ty = int(h * 0.30)
            g[ty : ty + mull, :] = trim * 0.55
            col[wy0:wy1, wx0:wx1] = g
            m = np.ones((h, w))
            m[:, cx - mull // 2 : cx + (mull + 1) // 2] = 0
            m[ty : ty + mull, :] = 0
            mask[wy0:wy1, wx0:wx1] = m
            if style != "glass":
                # lintel + sill
                col[wy0 - 6 : wy0 - 1, wx0 - 4 : wx1 + 4] = trim * 0.97
                col[wy1 + 1 : wy1 + 6, wx0 - 6 : wx1 + 6] = trim
                col[wy1 + 6 : wy1 + 9, wx0 - 6 : wx1 + 6] *= 0.55
                # recessed spandrel panel
                col[wy1 + 10 : min(oy + CELL - 2, wy1 + 26), wx0 + 4 : wx1 - 4] *= 0.86
            else:
                # dark spandrel band at the bottom of the cell (floor slab)
                col[oy + 101 : oy + CELL, ox + pier_w : ox + CELL - pier_w] = rgb(0x1B2A38) * (0.9 + 0.2 * rng.random())
            # lit?
            if rng.random() < lit_prob:
                warm = rng.random()
                if rng.random() < 0.14:
                    lc = np.array([0.55, 0.78, 1.0])  # cool TV / office light
                else:
                    lc = mix(np.array([1.0, 0.72, 0.38]), np.array([1.0, 0.92, 0.72]), warm)
                lvl = 0.55 + 0.45 * rng.random()
                e = np.ones((h, w, 3)) * lc[None, None, :] * lvl
                # soft vertical light falloff + blinds
                e *= (0.65 + 0.35 * gy / h)[:, :, None]
                blind = rng.random()
                if blind < 0.35:
                    e[: int(h * (0.2 + 0.5 * rng.random())), :] *= 0.12
                e[:, cx - mull // 2 : cx + (mull + 1) // 2] = 0
                e[ty : ty + mull, :] = 0
                emit[wy0:wy1, wx0:wx1] = e
    # rain streaks down the facade
    streak = np.convolve(np.tile(np.random.default_rng(seed + 6).random(N), 3), np.ones(7) / 7, mode="same")[N : 2 * N]
    vgrad = np.linspace(0.0, 1.0, N)[:, None]
    col *= (1.0 - 0.10 * streak[None, :] * (0.4 + 0.6 * vgrad))[:, :, None]
    return col, emit, mask


def tex_facades():
    for style, seed in (("stone", 40), ("glass", 50), ("brick", 60)):
        c, e, m = _facade_common(style, seed)
        write_png("facade_%s.png" % style, c)
        write_png("facade_%s_emit.png" % style, e)
        write_png("facade_%s_mask.png" % style, m)


def tex_roof():
    base = full(rgb(0x6B6F73))
    col = base * (0.8 + 0.35 * fnoise(N, 2.4, 70))[:, :, None]
    y, x = grid()
    seam = ((x % 256) < 3)
    col = mix(col, col * 0.5, blur(seam.astype(np.float64), 0.8))
    gravel = np.random.default_rng(71).random((N, N)) > 0.97
    col = mix(col, rgb(0xB5B0A6), blur(gravel.astype(np.float64), 0.7) * 1.4)
    write_png("roof.png", col)


# ----------------------------------------------------------------------------- decals
def tex_medallion():
    n = 1024
    y, x = grid(n, n)
    cx = cy = (n - 1) / 2
    dx, dy = x - cx, y - cy
    r = np.sqrt(dx * dx + dy * dy)
    th = np.arctan2(dy, dx)
    gold = rgb(0xD9A441)
    navy = rgb(0x1B2B3E)
    teal = rgb(0x2A7F8F)
    col = full(navy, n, n)
    emit = np.zeros((n, n, 3))
    alpha = (r <= 506).astype(np.float64)
    # outer gold band
    band = (r > 470) & (r <= 506)
    col[band] = gold
    # teal tick band
    tb = (r > 420) & (r <= 466)
    ticks = (np.cos(th * 36) > 0.2)
    col[tb] = teal * 0.9
    col[tb & ticks] = teal * 1.25
    # art-deco sunburst: two fans of alternating wedges (gold inner fan, teal outer fan, offset)
    wedge = np.floor((th + np.pi) / (2 * np.pi) * 24).astype(int) % 24
    inner = (r > 150) & (r <= 292)
    outer = (r > 292) & (r <= 416)
    gold_w = inner & (wedge % 2 == 0)
    teal_w = outer & (wedge % 2 == 1)
    col[gold_w] = gold[None, :] * (0.78 + 0.22 * ((r[gold_w] - 150) / 142.0))[:, None]
    col[teal_w] = teal[None, :] * (0.8 + 0.3 * ((r[teal_w] - 292) / 124.0))[:, None]
    # thin gold rings
    for r0, w0 in ((416, 6), (292, 4), (150, 8)):
        col[np.abs(r - r0) < w0] = gold
    # centre disc with eight-point star
    cd = r <= 140
    col[cd] = navy * 1.2
    star = (np.abs(np.cos(th * 4)) ** 4 * 130 > r) & (r <= 130)
    col[star] = gold
    col[r <= 30] = teal * 1.3
    # emission: glow the thin rings, teal wedges, tick band and star
    ge = np.zeros((n, n))
    for r0, w0 in ((416, 6), (292, 4), (150, 8), (488, 4)):
        ge[np.abs(r - r0) < w0] = 1.0
    ge[teal_w] = 0.45
    ge[tb & ticks] = 0.7
    ge[star] = 0.9
    ge[r <= 30] = 1.0
    emit = ge[:, :, None] * np.array([0.35, 0.85, 1.0])[None, None, :]
    col *= (0.88 + 0.2 * fnoise(n, 2.0, 80))[:, :, None]
    write_png("medallion.png", np.dstack([col, alpha]))
    write_png("medallion_emit.png", emit)


def tex_spawn_ring():
    n = 512
    y, x = grid(n, n)
    c = (n - 1) / 2
    dx, dy = x - c, y - c
    r = np.sqrt(dx * dx + dy * dy)
    th = np.arctan2(dy, dx)
    a = np.zeros((n, n))
    a[(r > 226) & (r <= 250)] = 1.0                                     # outer ring
    a[(r > 196) & (r <= 206)] = 0.8                                     # inner ring
    a[((r > 206) & (r <= 226)) & (np.cos(th * 12) > 0.55)] = 0.9        # chevron ticks
    a[(r <= 190)] = 0.10                                                # faint disc
    a[(r <= 190) & (r > 60) & (np.abs(np.cos(th * 4)) > 0.985)] = 0.7   # cross hairs
    a[(r <= 22)] = 0.9
    a[r > 252] = 0.0
    a = blur(a, 0.8)
    colr = np.ones((n, n, 3)) * np.array([0.25, 0.8, 1.0])[None, None, :]
    write_png("spawn_ring.png", np.dstack([colr, a]))


def tex_training_pad():
    w, h = 1024, 256  # 16 px / stud, pad is 64 x 16 studs
    y, x = grid(h, w)
    base = full(rgb(0x7A2F2B), h, w) * (0.82 + 0.28 * fnoise(512, 1.5, 90, shape=(h, w)))[:, :, None]
    tiles = ((x // 32 + y // 32) % 2).astype(np.float64)
    base = mix(base * 0.92, base * 1.08, tiles)
    line = np.zeros((h, w))
    line[(y < 6) | (y > h - 7) | (x < 6) | (x > w - 7)] = 1
    line[(y > 12) & (y < 15) & (x > 12) & (x < w - 13)] = 0.6
    line[(y > h - 16) & (y < h - 13) & (x > 12) & (x < w - 13)] = 0.6
    for px in (144, 384, 624, 864):  # dummy positions x = -15, 0, 15, 30 (pad x range -24..40)
        d = np.sqrt((x - px) ** 2 + (y - 128) ** 2)
        for rr in (28, 56):
            line[np.abs(d - rr) < 2.5] = 1.0
        line[(np.abs(x - px) < 2) & (np.abs(y - 128) < 70)] = 0.8
        line[(np.abs(y - 128) < 2) & (np.abs(x - px) < 70)] = 0.8
    col = mix(base, rgb(0xF2E8D8), blur(line, 0.7))
    col *= (0.92 + 0.1 * fnoise(512, 0.6, 91, shape=(h, w)))[:, :, None]
    write_png("training_pad.png", col)


def tex_neon_panel():
    # generic dark sign panel with a lit border, used behind neon lettering
    n = 512
    y, x = grid(n, n)
    col = full(rgb(0x14181F), n, n) * (0.9 + 0.2 * fnoise(n, 2.0, 95))[:, :, None]
    edge = (x < 14) | (x > n - 15) | (y < 14) | (y > n - 15)
    col = mix(col, rgb(0xD9A441), blur(edge.astype(np.float64), 0.8))
    write_png("sign_panel.png", col)


def tex_arch_gate():
    # portal gate: glowing soft white/cyan gradient with light beams (exit portal face)
    n = 512
    y, x = grid(n, n)
    v = np.clip(1.0 - np.abs(x - n / 2) / (n / 2), 0, 1)
    h = np.clip(1.0 - np.abs(y - n / 2) / (n / 2), 0, 1)
    swirl = fnoise(n, 2.2, 96)
    a = np.clip(0.35 + 0.65 * (v ** 0.6) * (h ** 0.35), 0, 1) * (0.7 + 0.5 * swirl)
    col = mix(full(rgb(0x7FD6FF), n, n), full(rgb(0xFFFFFF), n, n), np.clip(a, 0, 1))
    write_png("portal_glow.png", col * 1.0)


def main():
    tex_asphalt()
    tex_sidewalk()
    tex_concrete()
    tex_grass()
    tex_foliage()
    tex_wood()
    tex_hazard()
    tex_awning("awning_red.png", 0xC63B32, 0xF3EBDD, 100)
    tex_awning("awning_teal.png", 0x1F8A8C, 0xF3EBDD, 101)
    tex_awning("awning_gold.png", 0xD9A441, 0x2B3A4D, 102)
    tex_container("container_red.png", 0xA8372C, 110)
    tex_container("container_teal.png", 0x2C7F86, 112)
    tex_container("container_ochre.png", 0xC48A2B, 114)
    tex_steel()
    tex_gold()
    tex_roof()
    tex_facades()
    tex_medallion()
    tex_spawn_ring()
    tex_training_pad()
    tex_neon_panel()
    tex_arch_gate()
    print("done")


if __name__ == "__main__":
    main()
