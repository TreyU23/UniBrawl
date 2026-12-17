"""Builds the Metropolis (World 1) concept scene and saves metropolis.blend.

    blender -b --factory-startup -P build_metropolis.py

Deterministic: same script -> same scene. Textures come from ./textures (see gen_textures.py).
Layout numbers come straight from src/shared/Worlds.luau + src/server/WorldService.luau:
    arena 320x320 studs, spawn ring r=115 (8 points), centre platform 40x40x3, cover band r=28..80,
    exit portal 9x12x1.5 at z=+154 (y=6), 4 training dummies at x=-15,0,15,30 / z=+40.
"""
import math
import os
import random
import sys

import bpy

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)

import mm_mood  # noqa: E402
import mm_props as P  # noqa: E402
from mm_lib import *  # noqa: E402,F401,F403
import mm_lib as L  # noqa: E402

PI = math.pi
BAY = 3.2            # facade bay width (studs); texture tile = 8 bays x 8 floors = 25.6 x 32
E0 = 140.8           # inner edge of the perimeter building ring (= 44 bays)
OUT = 160.0          # arena half-size (invisible walls start here)
DEPTH = 19.2         # perimeter building depth (6 bays) -> back wall at exactly 160
GATE_X = 28.8        # half-width reserved for the four gateways
BLEND_PATH = os.path.join(HERE, "metropolis.blend")

# ============================================================================== reset + materials
bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene


def make_materials():
    m_tex("M_Asphalt", "asphalt.png", (24, 24), rough=0.82, bump=0.30, bump_dist=0.04)
    m_tex("M_Sidewalk", "sidewalk.png", (32, 32), rough=0.80, bump=0.25)
    m_tex("M_Plaza", "sidewalk.png", (16, 16), rough=0.40, tint=lin(0xB9CBD6), bump=0.20)
    m_tex("M_Cobble", "sidewalk.png", (12, 12), rough=0.75, tint=lin(0xD8BE96), bump=0.30)
    m_tex("M_Concrete", "concrete.png", (20, 20), rough=0.85, bump=0.35)
    m_tex("M_Roof", "roof.png", (16, 16), rough=0.9, bump=0.2)
    m_tex("M_Grass", "grass.png", (16, 16), rough=0.95, bump=0.5, bump_dist=0.08)
    m_tex("M_Foliage", "foliage.png", (8, 8), rough=0.9, bump=0.35)
    m_tex("M_Bush", "foliage.png", (4, 4), rough=0.9, bump=0.35)
    m_tex("M_Gold", "gold_brushed.png", (8, 8), rough=0.30, metal=1.0)
    m_tex("M_Steel", "steel.png", (8, 8), rough=0.40, metal=0.9)
    m_tex("M_Trim", "concrete.png", (12, 12), rough=0.70, tint=lin(0xEAE0C6), bump=0.2)
    m_tex("M_Wood", "wood_crate.png", (6, 6), rough=0.75, bump=0.3)
    m_tex("M_WoodDark", "wood_crate.png", (6, 6), rough=0.8, tint=(0.62, 0.50, 0.42, 1.0))
    m_tex("M_Hazard", "hazard_stripes.png", (6, 6), rough=0.7)
    m_tex("M_Awn_Red", "awning_red.png", (8, 8), rough=0.85)
    m_tex("M_Awn_Teal", "awning_teal.png", (8, 8), rough=0.85)
    m_tex("M_Awn_Gold", "awning_gold.png", (8, 8), rough=0.85)
    m_tex("M_Cont_Red", "container_red.png", (10, 8.5), rough=0.55, metal=0.3, bump=0.5, bump_dist=0.1)
    m_tex("M_Cont_Teal", "container_teal.png", (10, 8.5), rough=0.55, metal=0.3, bump=0.5, bump_dist=0.1)
    m_tex("M_Cont_Ochre", "container_ochre.png", (10, 8.5), rough=0.55, metal=0.3, bump=0.5, bump_dist=0.1)
    # plain / painted
    m_plain("M_DarkMetal", 0x23272E, 0.45, 0.8)
    m_plain("M_Rubber", 0x151515, 0.9)
    m_plain("M_Glass", 0x0B1822, 0.04, 0.0, spec=1.0)
    m_plain("M_Soil", 0x3B2A20, 0.95)
    m_plain("M_Bark", 0x5A4030, 0.9)
    m_plain("M_Water", 0x1F6F86, 0.02, 0.0, spec=1.0)
    m_plain("M_Kiosk", 0x1F5F58, 0.5, 0.2)
    m_plain("M_Rust", 0x6A3B22, 0.8, 0.5)
    m_plain("M_DumpGreen", 0x2F6B45, 0.6)
    m_plain("M_ConeOrange", 0xFF6A1A, 0.6)
    m_plain("M_CraneYellow", 0xE8B820, 0.55, 0.3)
    m_plain("M_FigShirt", 0x2F7FD0, 0.7)
    m_plain("M_FigPants", 0x2B3445, 0.8)
    m_plain("M_FigSkin", 0xE2B98F, 0.7)
    m_plain("M_DummyLegs", 0x7A5B3C, 0.7)
    m_plain("M_DummyBody", 0xE69640, 0.65)
    m_plain("M_DummyHead", 0xF0C878, 0.6)
    m_plain("M_TargetWhite", 0xF4EFE6, 0.6)
    m_plain("M_CarRed", 0xB3342B, 0.35, 0.3, coat=1.0)
    m_plain("M_CarWhite", 0xE9ECEF, 0.35, 0.3, coat=1.0)
    m_plain("M_CarYellow", 0xF2B705, 0.35, 0.3, coat=1.0)
    m_plain("M_CarBlue", 0x2F5DA8, 0.35, 0.3, coat=1.0)
    m_plain("M_CarGray", 0x7F8890, 0.35, 0.3, coat=1.0)
    m_plain("M_BusTeal", 0x1E8A8F, 0.35, 0.3, coat=1.0)
    m_plain("M_PaintYellow2", 0xE8B912, 0.6)
    m_plain("M_BlimpSkin", 0xE9E1CC, 0.6)
    m_plain("M_BlimpStripe", 0xC63B32, 0.6)
    m_plain("M_Black", 0x050505, 0.9)
    scorch = NB("M_Scorch", (8, 8))
    scorch.set("Base Color", lin(0x050505)).set("Roughness", 0.9).set("Alpha", 0.55)
    m_paint("M_PaintY", 0xE8B912)
    m_paint("M_PaintW", 0xEDEDE6)
    # emissive
    m_emit("M_LampGlow", 0xFFD9A0, 22.0, "lamp")
    m_emit("M_HeadGlow", 0xFFF2D0, 14.0, "lamp")
    m_emit("M_TailGlow", 0xFF2A1A, 8.0, "lamp")
    m_emit("M_Fire", 0xFF7A1A, 30.0, "fire")
    m_emit("M_NeonCyan", 0x35D0FF, 14.0, "sign")
    m_emit("M_NeonGold", 0xFFC44D, 12.0, "sign")
    m_emit("M_NeonPink", 0xFF4F9A, 12.0, "sign")
    m_emit("M_Clock", 0xFFF0D0, 7.0, "lamp")
    m_emit("M_TunnelLight", 0xFFB060, 14.0, "lamp")
    for n, c in (("Magenta", 0xFF00FF), ("Orange", 0xFF8800), ("Yellow", 0xFFFF00), ("Cyan", 0x00FFFF),
                 ("White", 0xFFFFFF), ("Red", 0xFF2020), ("Green", 0x20FF60)):
        m_emit("M_Dbg" + n, c, 10.0, "dbg")
    # facades (tile = 8 bays x 8 floors)
    m_facade("M_Facade_stone", "stone", (25.6, 32.0))
    m_facade("M_Facade_glass", "glass", (25.6, 32.0), rough_wall=0.35, win_glow=2.4)
    m_facade("M_Facade_brick", "brick", (25.6, 32.0))
    m_facade("M_Shop", "glass", (25.6, 20.0), rough_wall=0.3, win_glow=3.0)
    # special
    nb = NB("M_Medallion", (34, 34))
    t = nb.img("medallion.png")
    e = nb.img("medallion_emit.png")
    nb.link(t.outputs["Color"], nb.inp("Base Color"))
    nb.link(t.outputs["Alpha"], nb.inp("Alpha"))
    nb.set("Roughness", 0.32).set("Metallic", 0.25)
    nb.glow(e.outputs["Color"], 3.0, "ground")
    nb = NB("M_SpawnRing", (10, 10))
    t = nb.img("spawn_ring.png")
    nb.set("Base Color", lin(0x000000))
    nb.link(t.outputs["Alpha"], nb.inp("Alpha"))
    nb.glow(t.outputs["Color"], 16.0, "ground")
    m_tex("M_TrainingPad", "training_pad.png", (64, 16), rough=0.9, bump=0.2)
    nb = NB("M_Portal", (9, 12))
    t = nb.img("portal_glow.png")
    nb.set("Base Color", lin(0xFFFFFF)).set("Roughness", 0.2)
    nb.glow(t.outputs["Color"], 5.0, "portal")
    m_tex("M_SignPanel", "sign_panel.png", (8, 8), rough=0.5, metal=0.3)
    m_plain("M_TunnelDark", 0x050607, 0.9)


make_materials()

# ============================================================================== footprint bookkeeping
FOOT = []  # dict(label, kind, poly[(x,z)...])


def footprint(x, z, w, d, yaw_deg):
    """Corners of a w (local x) by d (local y) rect rotated like the Blender object, in ROBLOX (x, z)."""
    th = math.radians(yaw_deg)
    c, s = math.cos(th), math.sin(th)
    bx, by = x, -z
    pts = []
    for lx, ly in ((-w / 2, -d / 2), (w / 2, -d / 2), (w / 2, d / 2), (-w / 2, d / 2)):
        px = bx + lx * c - ly * s
        py = by + lx * s + ly * c
        pts.append((px, -py))
    return pts


def rect_poly(x0, x1, z0, z1):
    return [(x0, z0), (x1, z0), (x1, z1), (x0, z1)]


def _axes(poly):
    out = []
    for i in range(len(poly)):
        x1, z1 = poly[i]
        x2, z2 = poly[(i + 1) % len(poly)]
        ex, ez = x2 - x1, z2 - z1
        out.append((-ez, ex))
    return out


def polys_overlap(a, b, margin=0.0):
    for ax, az in _axes(a) + _axes(b):
        n = math.hypot(ax, az)
        if n == 0:
            continue
        ax, az = ax / n, az / n
        pa = [p[0] * ax + p[1] * az for p in a]
        pb = [p[0] * ax + p[1] * az for p in b]
        if max(pa) + margin <= min(pb) or max(pb) + margin <= min(pa):
            return False
    return True


SPAWNS = [(115 * math.cos(i / 8 * 2 * PI), 115 * math.sin(i / 8 * 2 * PI)) for i in range(8)]
DUMMIES = [(-30 + i * 15, 40) for i in range(1, 5)]  # WorldService: cx - 30 + i*15, cz + 40
PORTAL = (0.0, 154.0)

RESERVED = []
RESERVED.append(("plaza", rect_poly(-22, 22, -22, 22)))
RESERVED.append(("ramp+z", rect_poly(-8, 8, 20, 36)))
RESERVED.append(("ramp-z", rect_poly(-8, 8, -36, -20)))
RESERVED.append(("ramp+x", rect_poly(20, 36, -8, 8)))
RESERVED.append(("ramp-x", rect_poly(-36, -20, -8, 8)))
RESERVED.append(("training", rect_poly(-32, 48, 24, 56)))
RESERVED.append(("portal", rect_poly(-14, 14, 128, 160)))
for i, (sx, sz) in enumerate(SPAWNS):
    RESERVED.append(("spawn%d" % (i + 1), rect_poly(sx - 8, sx + 8, sz - 8, sz + 8)))

COVER = []   # (id, kind, x, z, yaw, w, d)
SKIPPED_DECOR = []


def register(label, kind, x, z, w, d, yaw, strict=False):
    poly = footprint(x, z, w, d, yaw)
    for rl, rp in RESERVED:
        if polys_overlap(poly, rp, 0.0):
            if strict:
                raise AssertionError("%s overlaps reserved zone %s" % (label, rl))
            SKIPPED_DECOR.append((label, "reserved " + rl))
            return False
    for f in FOOT:
        if polys_overlap(poly, f["poly"], 0.3):
            if strict:
                raise AssertionError("%s overlaps %s" % (label, f["label"]))
            SKIPPED_DECOR.append((label, "overlaps " + f["label"]))
            return False
    FOOT.append(dict(label=label, kind=kind, poly=poly, x=x, z=z, w=w, d=d, yaw=yaw))
    return True


# ============================================================================== collections
C = {}
for nm in ("Ground", "Roads", "Plaza", "Perimeter", "Gates", "Skyline", "Cover", "Decor", "Characters", "Sky", "Lighting", "Gameplay_Markers", "Cameras"):
    C[nm] = new_coll(nm)

CACHE = {}


def place(coll, key, fn, x, z, yaw=0.0, h=0.0, rot=None, name=None):
    loc = R(x, z, h)
    rz = math.radians(yaw)
    if key in CACHE:
        return link_copy(CACHE[key], name or key, coll, loc, rotz=rz, rot=rot)
    mb = fn()
    o = mb.build(coll, location=loc, rotz=rz, rot=rot)
    o.name = name or key
    CACHE[key] = o
    return o


def rect_box(mb, x0, x1, z0, z1, h0, h1, mat, top=None):
    mb.box(((x0 + x1) / 2, -(z0 + z1) / 2, (h0 + h1) / 2), (abs(x1 - x0), abs(z1 - z0), h1 - h0), mat, top=top)


def add_light(name, kind, loc, energy, color=(1, 1, 1), size=1.0, mood_scaled=True, coll=None, spot=None):
    ld = bpy.data.lights.new(name, kind)
    ld.energy = energy
    ld.color = color
    if kind == "POINT":
        ld.shadow_soft_size = size
    o = bpy.data.objects.new(name, ld)
    o.location = loc
    o["base_energy"] = energy
    o["mood_scaled"] = mood_scaled
    (coll or C["Lighting"]).objects.link(o)
    return o


# ============================================================================== ground, lots, curbs
def build_ground():
    mb = MB("ArenaFloor")
    mb.box((0, 0, -2.0), (320, 320, 4.0), "M_Asphalt")
    mb.build(C["Ground"])
    mb = MB("OuterCity")
    mb.box((0, 0, -3.0), (1400, 1400, 5.9), "M_Asphalt")  # top at -0.05, below the arena slab
    mb.build(C["Ground"])

    lots = MB("Lots")
    for sx in (-1, 1):
        for sz in (-1, 1):
            xa, xb = sorted((sx * 16, sx * E0))
            za, zb = sorted((sz * 16, sz * E0))
            rect_box(lots, xa, xb, za, zb, 0.0, 0.04, "M_Sidewalk")
    lots.build(C["Ground"])

    ov = MB("LotOverlays")
    rect_box(ov, 26, 134, -134, -26, 0.04, 0.09, "M_Grass")           # NE park lawn
    rect_box(ov, -134, -26, -134, -26, 0.04, 0.08, "M_Concrete")      # NW construction pad
    rect_box(ov, 26, 134, 26, 134, 0.04, 0.08, "M_Cobble")            # SE market paving
    rect_box(ov, -134, -26, 26, 134, 0.04, 0.08, "M_Asphalt")         # SW car park
    ov.build(C["Ground"])

    cb = MB("Curbs")
    cb.bevel = 0.1
    for sx in (-1, 1):
        for sz in (-1, 1):
            xa, xb = sorted((sx * 16, sx * 16.9))
            za, zb = sorted((sz * 16, sz * E0))
            rect_box(cb, xa, xb, za, zb, 0.0, 0.32, "M_Concrete")
            xa, xb = sorted((sx * 16, sx * E0))
            za, zb = sorted((sz * 16, sz * 16.9))
            rect_box(cb, xa, xb, za, zb, 0.0, 0.32, "M_Concrete")
    cb.build(C["Ground"])

    # park paths + fountain plaza ring (flat, walkable)
    pm = MB("ParkPaths")
    pm.box((76 * 1.0, 76 * 1.0, 0.1), (170, 5.0, 0.04), "M_Sidewalk", rotz=PI / 4)   # NE diagonal (Roblox (1,-1))
    pm.cyl((50, 50, 0.115), 13.0, 13.0, 0.04, "M_Plaza", seg=48)                      # fountain paving (Roblox 50,-50); not coplanar with the path
    pm.build(C["Ground"])


# ============================================================================== road markings
def build_markings():
    mk = MB("RoadMarkings")
    H0, H1 = 0.012, 0.034

    def strip(x0, x1, z0, z1, mat):
        rect_box(mk, x0, x1, z0, z1, H0, H1, mat)

    for s in (-1, 1):
        a, b = sorted((s * 36, s * (E0 - 3)))
        # NS avenue (runs along Roblox z): double yellow, dashed white lanes, white edge lines
        strip(-0.55, -0.25, a, b, "M_PaintY")
        strip(0.25, 0.55, a, b, "M_PaintY")
        for sx in (-14.4, 14.4):
            strip(sx - 0.15, sx + 0.15, a, b, "M_PaintW")
        # EW avenue (runs along Roblox x)
        strip(a, b, -0.55, -0.25, "M_PaintY")
        strip(a, b, 0.25, 0.55, "M_PaintY")
        for sz in (-14.4, 14.4):
            strip(a, b, sz - 0.15, sz + 0.15, "M_PaintW")
        # dashed lane dividers
        k = 38.0
        while k < E0 - 8:
            for lane in (-7.5, 7.5):
                za, zb = sorted((s * k, s * (k + 4.0)))
                strip(lane - 0.15, lane + 0.15, za, zb, "M_PaintW")
                strip(za, zb, lane - 0.15, lane + 0.15, "M_PaintW")
            k += 8.0
        # zebra crossings just outside the plaza ramps
        a2, b2 = sorted((s * 24.5, s * 29.5))
        for i in range(-5, 6):
            cx = i * 2.7
            strip(cx - 0.7, cx + 0.7, a2, b2, "M_PaintW")   # across the NS avenue
            strip(a2, b2, cx - 0.7, cx + 0.7, "M_PaintW")   # across the EW avenue
        # stop lines
        a3, b3 = sorted((s * 32.0, s * 32.7))
        strip(-14.4, -0.8, a3, b3, "M_PaintW")
        strip(0.8, 14.4, a3, b3, "M_PaintW")
        strip(a3, b3, -14.4, -0.8, "M_PaintW")
        strip(a3, b3, 0.8, 14.4, "M_PaintW")
    # car park bays (SW lot): lines every 6 studs
    for i in range(0, 17):
        x = -132 + i * 6.0
        strip(x - 0.15, x + 0.15, 96, 132, "M_PaintW")
    strip(-132, -30, 95.85, 96.15, "M_PaintW")
    mk.build(C["Roads"])

    # scorch marks in the SW lot (decals)
    sc = MB("Scorch")
    for (x, z, rad) in ((-48, 40, 8), (-40, 66, 9), (-64, 50, 5), (-100, 60, 6)):
        r = random.Random(int(abs(x) * 7 + abs(z)))
        for k in range(3):
            rr = rad * (1 - k * 0.22)
            sc.cyl((x + r.uniform(-2, 2), -(z + r.uniform(-2, 2)), 0.095 + 0.003 * k), rr, rr, 0.01, "M_Scorch", seg=20)
    sc.build(C["Roads"])


# ============================================================================== plaza + spire
def build_plaza():
    pz = C["Plaza"]
    mb = MB("PlazaDeck")
    mb.bevel = 0.1
    mb.box((0, 0, 1.5), (40, 40, 3.0), "M_Concrete", top="M_Plaza")
    mb.build(pz)

    # ramps (one per side, 12 wide, run 14 -> slope 12 deg)
    # prism(axis='x') extrudes along local x with the profile in (y, z): high edge at y=20 (deck), toe at y=34.
    ramp = MB("Ramp")
    ramp.prism([(20.0, 0.0), (34.0, 0.0), (20.0, 3.0)], 12.0, "M_Plaza", axis="x")
    ramp_obj = ramp.build(pz)
    ramp_obj.name = "Ramp_N"
    for i, rz in enumerate((PI / 2, PI, -PI / 2)):
        link_copy(ramp_obj, "Ramp_%d" % (i + 1), pz, (0, 0, 0), rotz=rz)

    # parapets + gold trim on the deck edges (gaps at the four ramps)
    par = MB("PlazaParapet")
    par.bevel = 0.06
    for sgn in (-1, 1):
        for edge in (-1, 1):
            # +/- y edges (segments along x), +/- x edges (segments along y)
            par.box((sgn * 13.0, edge * 19.5, 3.6), (14.0, 1.0, 1.2), "M_Trim")
            par.box((sgn * 13.0, edge * 19.5, 4.28), (14.3, 1.3, 0.2), "M_Gold")
            par.box((edge * 19.5, sgn * 13.0, 3.6), (1.0, 14.0, 1.2), "M_Trim")
            par.box((edge * 19.5, sgn * 13.0, 4.28), (1.3, 14.3, 0.2), "M_Gold")
    par.build(pz)

    # medallion inlay (alpha circle) on the deck
    md = MB("PlazaMedallion")
    r = 17.0
    z = 3.03
    md.quad((-r, -r, z), (r, -r, z), (r, r, z), (-r, r, z), "M_Medallion")
    md.build(pz)

    # Aegis Spire (central landmark, 7x7 footprint - well inside the 40x40 deck)
    sp = MB("AegisSpire")
    z0 = 3.0
    sp.bevel = 0.08
    sp.box((0, 0, z0 + 0.4), (7.0, 7.0, 0.8), "M_Trim")
    sp.box((0, 0, z0 + 1.2), (5.8, 5.8, 0.8), "M_Trim")
    sp.box((0, 0, z0 + 1.7), (6.2, 6.2, 0.22), "M_Gold")
    sp.cyl((0, 0, z0 + 22.0), 2.4, 0.9, 40.0, "M_Trim", seg=4, rot=(0, 0, PI / 4))
    for k in range(4):
        a = k * PI / 2
        sp.box((math.cos(a) * 2.0, math.sin(a) * 2.0, z0 + 12.0), (1.8, 0.35, 22.0), "M_Gold", rotz=a)   # radial fins
    for dz, rr in ((6.0, 2.2), (16.0, 1.7), (26.0, 1.3), (36.0, 1.05)):
        sp.torus((0, 0, z0 + dz), rr * 1.45, 0.16, "M_Gold", major=32, minor=8)
    sp.cyl((0, 0, z0 + 43.0), 1.6, 0.6, 2.6, "M_Gold", seg=16)
    sp.build(pz, location=(0, 0, 0))
    orb = MB("SpireOrb")
    orb.smooth_angle = 60
    orb.sphere((0, 0, z0 + 47.0), 2.6, "M_NeonCyan", seg=32, rings=20)
    orb.torus((0, 0, z0 + 47.0), 4.4, 0.22, "M_Gold", major=48, minor=8, rot=(0.35, 0, 0))
    orb.torus((0, 0, z0 + 47.0), 4.9, 0.2, "M_Gold", major=48, minor=8, rot=(-0.5, 0, 0.8))
    orb.build(pz)
    add_light("SpireGlow", "POINT", (0, 0, z0 + 47.0), 90000.0, (0.55, 0.85, 1.0), size=2.6, coll=C["Lighting"])

    # plaza lamps at the four deck corners
    for sx in (-1, 1):
        for sy in (-1, 1):
            o = place(C["Plaza"], "plaza_lamp", P.lamp, 0, 0, 0.0)
            o.location = (sx * 17.5, sy * 17.5, 3.0)
            o.rotation_euler = (0, 0, PI / 4 if sx * sy > 0 else -PI / 4)
            add_light("PlazaLamp", "POINT", (sx * 17.5, sy * 17.5, 3.0 + 12.6), 2200.0, (1.0, 0.8, 0.55), size=0.6)


# ============================================================================== buildings
STYLE_MAT = {"stone": "M_Facade_stone", "glass": "M_Facade_glass", "brick": "M_Facade_brick"}
TINTS = {
    "stone": [(1, 1, 1, 1), (0.95, 0.9, 0.86, 1), (0.86, 0.92, 1.0, 1), (1.0, 0.95, 0.85, 1)],
    "glass": [(1, 1, 1, 1), (0.8, 1.0, 1.0, 1), (0.85, 0.9, 1.1, 1)],
    "brick": [(1, 1, 1, 1), (0.92, 0.85, 0.85, 1), (1.05, 0.95, 0.9, 1)],
}


def face_box(mb, front, W, D, u0, u1, z0, z1, proud, mat, top=None):
    """Box attached to the `front` wall of a W x D building (local, origin at min corner)."""
    ln, h = u1 - u0, z1 - z0
    uc, zc = (u0 + u1) / 2, (z0 + z1) / 2
    if front == "+y":
        mb.box((uc, D + proud / 2, zc), (ln, proud, h), mat, top=top)
    elif front == "-y":
        mb.box((uc, -proud / 2, zc), (ln, proud, h), mat, top=top)
    elif front == "+x":
        mb.box((W + proud / 2, uc, zc), (proud, ln, h), mat, top=top)
    else:
        mb.box((-proud / 2, uc, zc), (proud, ln, h), mat, top=top)


def make_building(coll, name, xmin, ymin, wb, db, h0, tiers, style, tint, front, crown="flat", lod=0, seed=0, shop=True):
    """Axis-aligned art-deco tower. Origin at the min corner so facade UV cells line up with the walls.
    wb/db are bay counts. tiers = [(inset_bays, height), ...] stacked above the base block of height h0."""
    rng = random.Random(seed)
    W, D = wb * BAY, db * BAY
    mb = MB(name)
    fm = STYLE_MAT[style]
    z = 0.0
    ins = 0
    levels = [(0, h0)] + list(tiers)
    last = None
    for ti, (inset, h) in enumerate(levels):
        ins += inset
        i = ins * BAY
        w, d = W - 2 * i, D - 2 * i
        if w < 2 * BAY or d < 2 * BAY:
            break
        mb.box((i + w / 2, i + d / 2, z + h / 2), (w, d, h), fm, top="M_Roof")
        zt = z + h
        if lod < 2:
            mb.box((i + w / 2, i + d / 2, zt + 0.35), (w + 1.0, d + 1.0, 0.7), "M_Trim", top="M_Roof")   # cornice
            mb.box((i + w / 2, i + d / 2, zt - 0.9), (w + 0.35, d + 0.35, 0.34), "M_Gold")              # gold band
        last = (i, w, d, zt)
        if ti == 0 and lod == 0:
            # pilasters every 2 bays + shop-front band on the arena-facing wall
            nb = int(round((W if front in ("+y", "-y") else D) / BAY))
            span = W if front in ("+y", "-y") else D
            for k in range(0, nb + 1, 2):
                u = k * BAY
                face_box(mb, front, W, D, max(0, u - 0.45), min(span, u + 0.45), 0.0, h - 0.7, 0.7, "M_Trim")
            if shop:
                face_box(mb, front, W, D, 0.0, span, 0.0, 5.0, 0.35, "M_Shop")
                face_box(mb, front, W, D, 0.0, span, 5.0, 5.5, 0.9, "M_Gold")
        z = zt
    if last is not None:
        i, w, d, zt = last
        cx, cy = i + w / 2, i + d / 2
        if crown == "spire":
            r = min(w, d) * 0.30
            mb.cyl((cx, cy, zt + 0.7 + r * 1.6), r, 0.12, r * 3.2, "M_Gold", seg=4, rot=(0, 0, PI / 4))
            mb.sphere((cx, cy, zt + 0.7 + r * 3.3), 0.55, "M_Fire", seg=8, rings=6)
        elif crown == "tank":
            mb.cyl((cx - w * 0.2, cy, zt + 3.0), 2.4, 2.4, 6.0, "M_Rust", seg=12)
            mb.cyl((cx - w * 0.2, cy, zt + 6.6), 2.6, 0.2, 1.4, "M_DarkMetal", seg=12)
            mb.box((cx + w * 0.2, cy, zt + 2.0), (w * 0.28, d * 0.3, 4.0), "M_Concrete", top="M_Roof")
        elif crown == "dome":
            mb.sphere((cx, cy, zt + 0.7), min(w, d) * 0.32, "M_Gold", seg=24, rings=12, scale=(1, 1, 0.8))
            mb.cyl((cx, cy, zt + 0.7 + min(w, d) * 0.32 * 0.8 + 2.5), 0.35, 0.05, 5.0, "M_Gold", seg=6)
        elif crown == "step":
            mb.box((cx, cy, zt + 3.0), (w * 0.5, d * 0.5, 6.0), "M_Trim", top="M_Roof")
            mb.box((cx, cy, zt + 6.6), (w * 0.3, d * 0.3, 1.2), "M_Gold")
            mb.cyl((cx, cy, zt + 12.0), 0.3, 0.05, 10.0, "M_Steel", seg=6)
    o = mb.build(coll, location=(xmin, ymin, 0.0), color=tint)
    return o


def partition(total_bays, rng, lo=7, hi=12):
    parts, rem = [], total_bays
    while rem > 0:
        if rem < 14:
            parts.append(rem)
            break
        w = rng.randint(lo, min(hi, rem - lo))
        parts.append(w)
        rem -= w
    return parts


def pick_style(rng):
    r = rng.random()
    return "stone" if r < 0.5 else ("glass" if r < 0.78 else "brick")


def random_tiers(rng, wb, db):
    tiers = []
    if rng.random() < 0.9:
        tiers.append((1, rng.choice([16, 24, 32])))
        if rng.random() < 0.65 and min(wb, db) - 2 >= 5:
            tiers.append((1, rng.choice([16, 24, 28])))
            if rng.random() < 0.4 and min(wb, db) - 4 >= 4:
                tiers.append((1, rng.choice([12, 16])))
    return tiers


def build_perimeter():
    rng = random.Random(2024)
    pc = C["Perimeter"]
    count = 0
    # (front face, ymin/xmin function, axis)
    bays_run = 35  # (E0 - GATE_X)/BAY
    assert abs(bays_run * BAY - (E0 - GATE_X)) < 1e-6
    sides = {
        "N": dict(front="-y", ylo=E0, runs_axis="x"),
        "S": dict(front="+y", ylo=-OUT, runs_axis="x"),
        "E": dict(front="-x", xlo=E0, runs_axis="y"),
        "W": dict(front="+x", xlo=-OUT, runs_axis="y"),
    }
    for sname, sd in sides.items():
        for sgn in (-1, 1):
            parts = partition(bays_run, rng)
            pos = GATE_X if sgn > 0 else -E0
            if sgn > 0:
                order = parts
            else:
                order = parts
            for bi, nb in enumerate(order):
                db = 6
                h0 = rng.choice([40, 48, 56, 64])
                tiers = random_tiers(rng, nb, db)
                style = pick_style(rng)
                tint = rng.choice(TINTS[style])
                crown = rng.choice(["spire", "tank", "step", "dome", "tank"])
                if sd["runs_axis"] == "x":
                    xmin, ymin = pos, sd["ylo"]
                    wb, dbb = nb, db
                else:
                    xmin, ymin = sd["xlo"], pos
                    wb, dbb = db, nb
                make_building(pc, "Bld_%s%+d_%d" % (sname, sgn, bi), xmin, ymin, wb, dbb, h0, tiers, style, tint, sd["front"], crown, 0, rng.randint(0, 9999))
                pos += nb * BAY
                count += 1
    # four corner towers (6x6 bays), taller
    for sx in (-1, 1):
        for sy in (-1, 1):
            xmin = E0 if sx > 0 else -OUT
            ymin = E0 if sy > 0 else -OUT
            fr = "-y" if sy > 0 else "+y"
            make_building(pc, "Corner_%d%d" % (sx, sy), xmin, ymin, 6, 6, 64, [(1, 24), (1, 24), (1, 16)], "stone", (1, 1, 1, 1), fr, "spire", 0, 77 + sx * 3 + sy, shop=True)
            count += 1
    return count


# ============================================================================== gateways
def build_gate(kind):
    """Gateway in a local frame: x across the avenue, y from the arena edge (0) to the outer wall (19.2), z up."""
    gc = C["Gates"]
    empty = bpy.data.objects.new("Gate_" + kind, None)
    gc.objects.link(empty)
    parts = []

    def add(mb, name, **kw):
        o = mb.build(gc, **kw)
        o.name = name
        o.parent = empty
        parts.append(o)
        return o

    def parented(o):
        o.parent = empty
        return o

    H = {"station": 72.0, "victory": 80.0, "metro": 48.0}[kind]
    hb = {"station": 24.0, "victory": 26.0, "metro": 14.0}[kind]
    rin = {"station": 18.0, "victory": 18.0, "metro": 14.0}[kind]
    rout = rin + (3.6 if kind != "metro" else 3.0)
    fm = "M_Facade_stone" if kind != "metro" else "M_Facade_brick"

    mb = MB("GatePylons_" + kind)
    mb.bevel = 0.0
    for sx in (-1, 1):
        cx = sx * 25.6
        mb.box((cx, DEPTH / 2, H / 2), (6.4, DEPTH, H), fm, top="M_Roof")
        mb.box((cx, DEPTH / 2, H + 0.4), (7.8, DEPTH + 1.2, 0.8), "M_Trim", top="M_Roof")
        mb.box((cx, DEPTH / 2, H - 1.2), (6.8, DEPTH + 0.4, 0.4), "M_Gold")
        for fx in (-2.9, 2.9):                                  # gold fins on the pylon front
            mb.box((cx + fx, -0.3, H * 0.5), (0.45, 0.7, H - 6.0), "M_Gold")
        mb.cyl((cx, DEPTH / 2, H + 0.8 + 4.5), 2.8, 0.0, 9.0, "M_Gold", seg=4, rot=(0, 0, PI / 4))
        mb.sphere((cx, DEPTH / 2, H + 11.0), 0.9, "M_NeonGold", seg=12, rings=8)
    # back wall
    hw = H - 10.0
    mb.box((0, DEPTH - 2.0, hw / 2), (44.8, 4.0, hw), fm if kind != "metro" else "M_Concrete", top="M_Roof")
    # jambs, lintel
    for sx in (-1, 1):
        w = 22.4 - rin
        mb.box((sx * (rin + w / 2), 2.0, hb / 2), (w, 4.0, hb), "M_Trim", top="M_Roof")
    lz = hb + rout + 1.0
    mb.box((0, 3.0, lz + 2.2), (44.8, 6.0, 4.4), "M_Trim", top="M_Roof")
    mb.box((0, 3.0, lz + 0.4), (44.8, 6.4, 0.5), "M_Gold")
    mb.box((0, 3.0, lz + 4.3), (45.2, 6.6, 0.5), "M_Gold")
    mb.arch(0.0, hb, rin, rout, 4.0, "M_Trim", steps=28, y0=0.0)
    mb.arch(0.0, hb, rin - 0.6, rin, 4.4, "M_Gold", steps=28, y0=-0.3)
    add(mb, "Gate_%s_body" % kind, smooth=None)

    ex = MB("GateDetail_" + kind)
    if kind == "station":
        # exit portal: 9 x 12 glow panel + frame, exactly at Roblox z=154 (local y=13.2), centre height 6
        ex.box((0, 14.0, 6.2), (10.6, 1.6, 12.4), "M_Gold")
        ex.quad((-4.5, 13.18, 0.0), (4.5, 13.18, 0.0), (4.5, 13.18, 12.0), (-4.5, 13.18, 12.0), "M_Portal")
        ex.box((0, 12.0, 0.15), (13.0, 5.0, 0.3), "M_Trim")                    # threshold step
        # clock in the back wall
        ex.cyl((0, DEPTH - 4.3, 56.0), 5.2, 5.2, 0.5, "M_Clock", seg=40, rot=(PI / 2, 0, 0))
        ex.torus((0, DEPTH - 4.6, 56.0), 5.3, 0.38, "M_Gold", major=48, minor=8, rot=(PI / 2, 0, 0))
        ex.box((0, DEPTH - 4.65, 57.6), (0.35, 0.2, 3.4), "M_DarkMetal")
        ex.box((1.2, DEPTH - 4.65, 56.0), (2.6, 0.2, 0.35), "M_DarkMetal")
        # stained glass fan over the portal
        ex.cyl((0, DEPTH - 4.3, 33.5), 8.0, 8.0, 0.4, "M_NeonCyan", seg=32, rot=(PI / 2, 0, 0))
        ex.torus((0, DEPTH - 4.5, 33.5), 8.2, 0.3, "M_Gold", major=40, minor=8, rot=(PI / 2, 0, 0))
    elif kind == "victory":
        ex.quad((-13, DEPTH - 4.05, 17), (13, DEPTH - 4.05, 17), (13, DEPTH - 4.05, 43), (-13, DEPTH - 4.05, 43), "M_Medallion")
        ex.cyl((0, DEPTH - 4.3, 60.0), 5.0, 5.0, 0.5, "M_NeonCyan", seg=32, rot=(PI / 2, 0, 0))
        ex.torus((0, DEPTH - 4.6, 60.0), 5.1, 0.35, "M_Gold", major=40, minor=8, rot=(PI / 2, 0, 0))
    else:
        # metro tunnel mouth: dark recess with light strips
        ex.box((0, 12.5, 7.0), (28.0, 13.0, 14.0), "M_TunnelDark")
        ex.cyl((0, 12.5, 14.0), 14.0, 14.0, 13.0, "M_TunnelDark", seg=40, rot=(PI / 2, 0, 0))
        for sx in (-1, 1):
            ex.box((sx * 13.2, 12.5, 11.0), (0.3, 12.0, 0.3), "M_TunnelLight")
            ex.box((sx * 13.2, 12.5, 5.0), (0.3, 12.0, 0.3), "M_TunnelLight")
        ex.box((0, 18.2, 0.04), (28.0, 1.0, 0.08), "M_NeonGold")
    add(ex, "Gate_%s_detail" % kind, smooth=None)

    # lettering
    label = {"station": "LOBBY STATION", "victory": "HEROES GATE", "metro": "METRO"}[kind]
    sz = {"station": 2.6, "victory": 3.0, "metro": 2.9}[kind]
    mat = "M_NeonGold" if kind != "metro" else "M_NeonCyan"
    t = text_obj(label, sz, mat, gc, (0, -0.25, lz + 2.2), rot=(PI / 2, 0, 0), extrude=0.3)
    parented(t)

    lights = []
    if kind == "station":
        lights.append(add_light("PortalLight", "POINT", (0, 10.0, 6.5), 6000.0, (0.55, 0.85, 1.0), size=2.0, mood_scaled=False, coll=gc))
    elif kind == "metro":
        lights.append(add_light("TunnelLight", "POINT", (0, 9.0, 7.0), 2500.0, (1.0, 0.65, 0.35), size=1.5, coll=gc))
    else:
        lights.append(add_light("GateUplight", "POINT", (0, 8.0, 24.0), 4000.0, (1.0, 0.8, 0.5), size=2.0, coll=gc))
    for l in lights:
        parented(l)
    return empty


def build_gates():
    specs = [
        ("station", (0, -E0, 0), PI),         # south: Roblox +Z (portal at z = +154)
        ("victory", (0, E0, 0), 0.0),          # north: Roblox -Z
        ("metro", (E0, 0, 0), -PI / 2),        # east: Roblox +X
        ("metro", (-E0, 0, 0), PI / 2),        # west: Roblox -X
    ]
    for i, (kind, loc, rz) in enumerate(specs):
        e = build_gate(kind)
        e.name = "Gate_%s_%d" % (kind, i)
        e.location = loc
        e.rotation_euler = (0, 0, rz)


# ============================================================================== skyline + blimps
HERO_CAM = R(175, 215, 165)


def _dist_to_segment(px, py, ax, ay, bx, by):
    dx, dy = bx - ax, by - ay
    t = max(0.0, min(1.0, ((px - ax) * dx + (py - ay) * dy) / (dx * dx + dy * dy)))
    return math.hypot(px - (ax + t * dx), py - (ay + t * dy))


def build_skyline():
    rng = random.Random(99)
    sc = C["Skyline"]
    n = 0
    step = 52.0
    cells = range(-9, 10)
    for gx in cells:
        for gy in cells:
            cx, cy = gx * step, gy * step
            if max(abs(cx), abs(cy)) < 186:
                continue
            # keep a sight-line corridor clear for the aerial hero camera (it sits above the SE skyline)
            if _dist_to_segment(cx, cy, HERO_CAM.x, HERO_CAM.y, 0.0, 0.0) < 62.0:
                continue
            wb = rng.choice([6, 7, 8, 9, 10])
            db = rng.choice([6, 7, 8, 9, 10])
            W, D = wb * BAY, db * BAY
            x0 = cx - W / 2 + rng.uniform(-3, 3)
            y0 = cy - D / 2 + rng.uniform(-3, 3)
            dist = math.hypot(cx, cy)
            base = 56 + rng.random() * 100 + max(0.0, 380 - dist) * 0.16
            if rng.random() < 0.07:
                base += 110 + rng.random() * 90
            h0 = max(32, int(base // 4) * 4)
            tiers = [(1, max(12, int((h0 * rng.uniform(0.25, 0.5)) // 4) * 4))]
            if min(wb, db) >= 7 and rng.random() < 0.7:
                tiers.append((1, max(12, int((h0 * rng.uniform(0.2, 0.35)) // 4) * 4)))
            style = "glass" if h0 > 140 or rng.random() < 0.3 else pick_style(rng)
            lod = 1 if dist > 300 else 0
            front = "-y"
            make_building(sc, "Sky_%d" % n, x0, y0, wb, db, h0, tiers, style, rng.choice(TINTS[style]), front,
                          rng.choice(["spire", "dome", "step", "flat", "spire"]), lod + 1, rng.randint(0, 9999), shop=False)
            n += 1
    return n


def build_blimp(coll, name, loc, rotz, scale=1.0):
    mb = MB(name)
    mb.smooth_angle = 55
    mb.sphere((0, 0, 0), 1.0, "M_BlimpSkin", seg=40, rings=20, scale=(34 * scale, 9 * scale, 9 * scale))
    for k in (-0.55, 0.0, 0.55):
        mb.torus((k * 34 * scale, 0, 0), 9.0 * scale * math.sqrt(max(0.01, 1 - k * k)) * 1.0, 0.45 * scale, "M_BlimpStripe", major=36, minor=6, rot=(0, PI / 2, 0))
    s = scale
    mb.box((-30 * s, 0, 5.5 * s), (7 * s, 0.5 * s, 6 * s), "M_BlimpStripe")     # tail fins
    mb.box((-30 * s, 0, -5.5 * s), (7 * s, 0.5 * s, 6 * s), "M_BlimpStripe")
    mb.box((-30 * s, 5.5 * s, 0), (7 * s, 6 * s, 0.5 * s), "M_BlimpStripe")
    mb.box((-30 * s, -5.5 * s, 0), (7 * s, 6 * s, 0.5 * s), "M_BlimpStripe")
    mb.box((2 * scale, 0, -10.5 * scale), (10 * scale, 3.4 * scale, 3 * scale), "M_DarkMetal")
    mb.box((2 * scale, 0, -10.5 * scale), (9 * scale, 3.5 * scale, 1.2 * scale), "M_LampGlow")
    return mb.build(coll, location=loc, rotz=rotz)


# ============================================================================== layout of cover + decor
KINDS = {
    # kind: (builder, w, d)
    "taxi": (lambda: P.car("M_CarYellow", taxi=True, name="Taxi"), 12, 6),
    "sedan_blue": (lambda: P.car("M_CarBlue", name="SedanBlue"), 12, 6),
    "sedan_red": (lambda: P.car("M_CarRed", name="SedanRed"), 12, 6),
    "sedan_gray": (lambda: P.car("M_CarGray", name="SedanGray"), 12, 6),
    "van": (lambda: P.van("M_CarWhite"), 14, 6.5),
    "bus": (P.bus, 30, 8),
    "foodtruck": (P.food_truck, 14, 6.5),
    "container_red": (lambda: P.container("M_Cont_Red", "ContainerRed"), 20, 8),
    "container_teal": (lambda: P.container("M_Cont_Teal", "ContainerTeal"), 20, 8),
    "container_ochre": (lambda: P.container("M_Cont_Ochre", "ContainerOchre"), 20, 8),
    "crate": (P.crate, 6, 6),
    "barrier": (lambda: P.jersey_barrier(True), 8, 2),
    "hedge": (P.hedge, 12, 3),
    "planter": (P.planter, 8, 4),
    "fountain": (P.fountain, 14, 14),
    "tree": (lambda: P.tree(1), 3, 3),
    "tree2": (lambda: P.tree(2), 3, 3),
    "tree3": (lambda: P.tree(3), 3, 3),
    "stall_red": (lambda: P.stall("M_Awn_Red", "StallRed"), 9, 7),
    "stall_teal": (lambda: P.stall("M_Awn_Teal", "StallTeal"), 9, 7),
    "stall_gold": (lambda: P.stall("M_Awn_Gold", "StallGold"), 9, 7),
    "newsstand": (P.newsstand, 5.4, 4.4),
    "shelter": (P.bus_shelter, 12, 3.6),
    "barrel": (P.barrel_fire, 3, 3),
    "rubble": (P.rubble, 9, 8),
    "dumpster": (P.dumpster, 7, 4),
    "scaffold": (P.scaffold, 8.6, 8.6),
    "mixer": (P.cement_mixer, 4.6, 2.8),
    "overturned": (lambda: P.car("M_CarRed", name="Overturned"), 12, 6),
    "pallets": (P.pallet_stack, 4.4, 4.4),
    "bench": (P.bench, 4.4, 1.3),
    "lamp": (P.lamp, 7, 1.3),
    "hydrant": (P.hydrant, 1.2, 1.2),
    "bin": (P.trash_bin, 1.8, 1.8),
    "cone": (P.cone, 1.8, 1.8),
    "umbrella_teal": (lambda: P.umbrella_table("M_Awn_Teal", "UmbrellaTeal"), 6, 6),
    "umbrella_red": (lambda: P.umbrella_table("M_Awn_Red", "UmbrellaRed"), 6, 6),
    "umbrella_gold": (lambda: P.umbrella_table("M_Awn_Gold", "UmbrellaGold"), 6, 6),
    "crane": (P.crane, 4.6, 4.6),
}

# (id, kind, x, z, yaw_deg)   Roblox x/z. All cover pieces sit in the r = 28..80 band (checked below).
COVER_LAYOUT = [
    # --- avenues: abandoned traffic
    ("V1", "taxi", -9, -46, 78), ("V2", "sedan_blue", 8, -64, 102), ("V3", "van", -8, -76, 88),
    ("V4", "bus", 58, 7, 4), ("V5", "taxi", -60, -8, 176), ("V6", "sedan_red", -72, 9, 8),
    ("V7", "sedan_gray", 46, -8, 2), ("V8", "sedan_blue", 7, 66, 95), ("V9", "van", -8, 78, 85),
    # --- NE: Hero Park
    ("P1", "fountain", 50, -50, 0), ("P2", "hedge", 44, -30, 0), ("P3", "hedge", 30, -44, 90),
    ("P4", "tree", 68, -34, 0), ("P5", "tree2", 38, -68, 0), ("P6", "planter", 62, -44, 0), ("P7", "planter", 40, -60, 90),
    # --- NW: construction site
    ("C1", "container_red", -50, -42, 0), ("C2", "container_teal", -44, -62, 90), ("C3", "crate", -64, -34, 0),
    ("C4", "crate", -34, -52, 14), ("C5", "barrier", -40, -30, 0), ("C6", "barrier", -74, -28, 20),
    ("C7", "mixer", -56, -56, 30), ("C8", "scaffold", -32, -70, 0), ("C9", "barrier", -28, -40, 90),
    # --- SE: night market
    ("M1", "stall_red", 62, 36, 0), ("M2", "stall_teal", 60, 48, 0), ("M3", "stall_gold", 72, 32, 0),
    ("M4", "foodtruck", 48, 60, 0), ("M5", "newsstand", 38, 66, 0), ("M6", "shelter", 24, 70, 0),
    # --- SW: aftermath car park
    ("W1", "overturned", -48, 40, 30), ("W2", "taxi", -40, 66, -25), ("W3", "barrier", -62, 40, 90),
    ("W4", "barrier", -38, 54, 10), ("W5", "barrel", -56, 52, 0), ("W6", "rubble", -66, 30, 0), ("W7", "dumpster", -48, 50, 0),
]


def build_cover():
    for (cid, kind, x, z, yaw) in COVER_LAYOUT:
        fn, w, d = KINDS[kind]
        r = math.hypot(x, z)
        assert 28.0 <= r <= 80.0, "%s centre radius %.1f outside the 28..80 cover band" % (cid, r)
        register(cid, "cover", x, z, w, d, yaw, strict=True)
        COVER.append((cid, kind, x, z, yaw, w, d))
        if kind == "overturned":
            o = place(C["Cover"], "overturned_%s" % cid, fn, x, z, 0.0, h=5.2, rot=(PI, 0, math.radians(yaw)))
        else:
            o = place(C["Cover"], kind, fn, x, z, yaw)
        o.name = "Cover_%s_%s" % (cid, kind)
    # lights for the burning barrels
    for (cid, kind, x, z, yaw, w, d) in COVER:
        if kind == "barrel":
            add_light("BarrelFire_%s" % cid, "POINT", R(x, z, 4.8), 1400.0, (1.0, 0.45, 0.15), size=0.8, mood_scaled=False)
        if kind == "fountain":
            add_light("FountainGlow", "POINT", R(x, z, 6.0), 800.0, (0.6, 0.9, 1.0), size=0.5)


def decor(kind, x, z, yaw=0.0, h=0.0, w=None, d=None, key=None, rot=None, check=True):
    fn, kw, kd = KINDS[kind]
    w = w or kw
    d = d or kd
    if check and not register("%s@%g,%g" % (kind, x, z), "decor", x, z, w, d, yaw):
        return None
    return place(C["Decor"], key or kind, fn, x, z, yaw, h=h, rot=rot, name="Decor_%s" % kind)


def build_decor():
    # street lamps along both avenues (arms across the road)
    zs = (-132, -108, -84, -60, -36, 36, 60, 84, 108, 132)
    for s in (-19.0, 19.0):
        for z in zs:
            o = decor("lamp", s, z, 0.0)
            if o is not None and abs(z) in (36, 84, 132):
                add_light("StreetLamp", "POINT", R(s, z, 12.8), 1300.0, (1.0, 0.8, 0.55), size=0.5)
            o2 = decor("lamp", z, s, 90.0)
            if o2 is not None and abs(z) in (36, 84, 132):
                add_light("StreetLamp", "POINT", R(z, s, 12.8), 1300.0, (1.0, 0.8, 0.55), size=0.5)
    # street trees on the avenue sidewalks (between the lamps)
    for s in (-22.0, 22.0):
        for z in (-120, -96, -72, -48, 48, 72, 96, 120):
            decor("tree3" if int(z) % 3 else "tree", s, z, 0.0)
            decor("tree2" if int(z) % 3 else "tree3", z, s, 0.0)
    # park
    for (x, z) in ((112, -34), (122, -62), (104, -100), (70, -112), (40, -104), (122, -112), (92, -50), (30, -90)):
        decor("tree2", x, z)
    for (x, z, yaw) in ((50, -38.5, 0), (50, -61.5, 180), (35.0, -50, 90), (65.0, -50, -90)):
        decor("bench", x, z, yaw)
    for (x, z) in ((36, -36), (62, -58), (24, -80), (24, -100)):
        decor("bin", x, z)
    # market
    for (k, x, z) in (("umbrella_teal", 100, 44), ("umbrella_red", 112, 60), ("umbrella_gold", 94, 62), ("umbrella_red", 108, 30), ("umbrella_teal", 92, 96), ("umbrella_gold", 118, 100)):
        decor(k, x, z)
    # construction
    decor("container_ochre", -108, -44, 90)
    decor("container_red", -108, -44, 90, h=8.5, check=False, key="container_red")
    decor("container_teal", -110, -84, 0)
    decor("pallets", -100, -104)
    decor("pallets", -92, -110)
    decor("crate", -118, -60)
    decor("crane", -112, -112)
    for (x, z) in ((-24, -60), (-24, -40), (-24, -90), (-60, -24), (-100, -24)):
        decor("cone", x, z)
    # aftermath
    decor("barrel", -100, 60)
    decor("barrel", -96, 66)
    decor("overturned", -110, 90, 70, h=5.2, rot=(PI, 0, math.radians(70)), key="overturned_decor")
    decor("rubble", -122, 50)
    decor("dumpster", -90, 104)
    for (x, z) in (((-24, 96)), (-24, 120)):
        decor("cone", x, z)
    # fire hydrants at the avenue corners
    for (x, z) in ((18, -26), (-18, -26), (-18, 26), (26, 18), (-26, 18), (26, -18), (-26, -18)):
        decor("hydrant", x, z)
    for (x, z) in ((20, -34), (-20, -34), (-20, 34)):
        decor("bin", x, z)
    # more traffic cones around the training yard (dummy zone itself stays open)
    for (x, z) in ((-27, 58), (51, 58)):
        decor("cone", x, z)
    # barrel lights
    for o in list(C["Decor"].objects):
        if o.name.startswith("Decor_barrel"):
            loc = o.location
            add_light("BarrelFire_decor", "POINT", (loc.x, loc.y, 4.8), 1400.0, (1.0, 0.45, 0.15), size=0.8, mood_scaled=False)


def build_characters():
    cc = C["Characters"]
    for i, (x, z) in enumerate(DUMMIES):
        o = place(cc, "dummy", P.training_dummy, x, z, 0.0, name="TrainingDummy_%d" % (i + 1))
    figs = [("M_FigShirt", 9, 84, 200, False), ("M_CarRed", 13, 88, 160, True), ("M_Awn_Gold", -12, 90, 185, False)]
    for i, (shirt, x, z, yaw, up) in enumerate(figs):
        key = "fig_%d" % i
        place(cc, key, lambda s=shirt, u=up: P.blocky_figure(s, "M_FigPants", "Figure", u), x, z, yaw, name="Scale_Avatar_%d" % (i + 1))


def build_decals():
    dc = C["Roads"]
    sp = MB("SpawnPads")
    for (sx, sz) in SPAWNS:
        r = 5.0
        z = 0.14
        cx, cy = sx, -sz
        sp.quad((cx - r, cy - r, z), (cx + r, cy - r, z), (cx + r, cy + r, z), (cx - r, cy + r, z), "M_SpawnRing")
    sp.build(dc)
    for (sx, sz) in SPAWNS:
        add_light("SpawnGlow", "POINT", R(sx, sz, 2.0), 600.0, (0.35, 0.85, 1.0), size=0.5, mood_scaled=False)
    tp = MB("TrainingPad")
    x0, x1, z0, z1 = -24.0, 40.0, 32.0, 48.0
    zz = 0.12
    tp.quad((x0, -z1, zz), (x1, -z1, zz), (x1, -z0, zz), (x0, -z0, zz), "M_TrainingPad")
    tp.build(dc)
    text_obj("TRAINING YARD", 2.0, "M_NeonCyan", C["Decor"], R(8, 49.1, 10.6), rot=(PI / 2, 0, PI), extrude=0.2)
    # sign gantry for the yard (high enough to clear avatars and sight-lines down the avenue)
    gm = MB("YardGantry")
    gm.bevel = 0.06
    for xx in (-24.0, 40.0):
        gm.box((xx, -49.5, 6.5), (0.8, 0.8, 13.0), "M_DarkMetal")
    gm.box((8.0, -49.5, 12.7), (65.0, 0.8, 0.8), "M_DarkMetal")
    gm.box((8.0, -49.5, 10.6), (22.0, 0.4, 3.4), "M_DarkMetal")
    gm.box((8.0, -49.5, 8.8), (22.4, 0.6, 0.25), "M_Gold")
    gm.build(C["Decor"])
    # same lettering on the south face: players arriving from the south spawn see this side
    text_obj("TRAINING YARD", 2.0, "M_NeonCyan", C["Decor"], R(8, 49.9, 10.6), rot=(PI / 2, 0, 0), extrude=0.2)


# ============================================================================== debug markers
def build_markers():
    mc = C["Gameplay_Markers"]
    mb = MB("DBG_Spawns")
    for (sx, sz) in SPAWNS:
        mb.cyl((sx, -sz, 6.0), 2.2, 2.2, 12.0, "M_DbgMagenta", seg=20)
    mb.build(mc)
    mb = MB("DBG_Dummies")
    for (dx, dz) in DUMMIES:
        mb.cyl((dx, -dz, 7.0), 1.4, 1.4, 14.0, "M_DbgOrange", seg=20)
    mb.build(mc)
    mb = MB("DBG_Portal")
    mb.box((PORTAL[0], -PORTAL[1], 6.0), (9.0, 1.5, 12.0), "M_DbgWhite")
    mb.build(mc)
    mb = MB("DBG_Platform40")
    for (cx, cy, sx, sy) in ((0, 20, 40.6, 0.6), (0, -20, 40.6, 0.6), (20, 0, 0.6, 40.6), (-20, 0, 0.6, 40.6)):
        mb.box((cx, cy, 3.4), (sx, sy, 0.6), "M_DbgCyan")
    mb.build(mc)
    mb = MB("DBG_Rings")
    for rr, mat in ((28, "M_DbgYellow"), (80, "M_DbgYellow"), (115, "M_DbgMagenta")):
        mb.torus((0, 0, 0.9), rr, 0.4, mat, major=180, minor=6)
    mb.build(mc)
    mb = MB("DBG_ArenaBounds")
    for (cx, cy, sx, sy) in ((0, 160, 320, 0.8), (0, -160, 320, 0.8), (160, 0, 0.8, 320), (-160, 0, 0.8, 320)):
        mb.box((cx, cy, 0.6), (sx, sy, 1.2), "M_DbgRed")
    mb.build(mc)
    mb = MB("DBG_CoverFootprints")
    for (cid, kind, x, z, yaw, w, d) in COVER:
        mb.box((x, -z, 0.5), (w, d, 1.0), "M_DbgGreen", rotz=math.radians(yaw))
    mb.build(mc)
    mc.hide_render = True


# ============================================================================== cameras + render settings
def add_camera(name, loc, target, lens=28.0, ortho=None, clip_end=3000.0):
    cd = bpy.data.cameras.new(name)
    cd.lens = lens
    cd.clip_start = 0.5
    cd.clip_end = clip_end
    if ortho:
        cd.type = "ORTHO"
        cd.ortho_scale = ortho
    o = bpy.data.objects.new(name, cd)
    o.location = loc
    C["Cameras"].objects.link(o)
    d = Vector(target) - Vector(loc)
    o.rotation_euler = d.to_track_quat("-Z", "Y").to_euler()
    return o


def setup_render():
    sc = bpy.context.scene
    sc.render.engine = "CYCLES"
    cy = sc.cycles
    cy.device = "CPU"
    cy.samples = 96
    cy.use_adaptive_sampling = True
    cy.adaptive_threshold = 0.02
    cy.use_denoising = True
    cy.denoiser = "OPENIMAGEDENOISE"
    cy.max_bounces = 6
    cy.diffuse_bounces = 3
    cy.glossy_bounces = 3
    cy.transmission_bounces = 2
    cy.volume_bounces = 0
    cy.transparent_max_bounces = 4
    cy.sample_clamp_indirect = 10.0
    cy.volume_step_rate = 2.0
    sc.render.resolution_x = 1600
    sc.render.resolution_y = 900
    sc.render.image_settings.file_format = "PNG"
    sc.view_settings.view_transform = "AgX"
    sc.display_settings.display_device = "sRGB"


# ============================================================================== main
def tri_count():
    t = 0
    for o in bpy.data.objects:
        if o.type == "MESH":
            t += sum(len(p.vertices) - 2 for p in o.data.polygons)
    return t


def main():
    build_ground()
    build_markings()
    build_plaza()
    n_perim = build_perimeter()
    build_gates()
    n_sky = build_skyline()
    build_cover()
    build_decor()
    build_characters()
    build_decals()
    build_markers()
    build_blimp(C["Sky"], "Blimp_A", (-250, 120, 175), math.radians(-30), 1.2)
    build_blimp(C["Sky"], "Blimp_B", (230, -210, 215), math.radians(25), 0.9)

    setup_render()
    mm_mood.setup_world(bpy.context.scene)
    mm_mood.apply_mood(bpy.context.scene, "golden")
    # cameras (Roblox coords -> Blender via R)
    add_camera("Cam_Hero_Aerial", HERO_CAM, R(-5, -15, 15), 32.0)
    add_camera("Cam_Street_Spawn", R(0, 108, 5.6), R(0, 0, 26), 22.0)
    add_camera("Cam_Training_Yard", R(0, 104, 25), R(8, 40, 2), 28.0)
    add_camera("Cam_Park_Fountain", R(100, -132, 21), R(48, -50, 7), 26.0)
    add_camera("Cam_Top_Layout", (0, 0, 500), (0, 0, 0), 50.0, ortho=336.0)
    bpy.context.scene.camera = bpy.data.objects["Cam_Hero_Aerial"]

    # sanity: no dangling references / report
    print("PERIMETER_BUILDINGS", n_perim, "SKYLINE_BUILDINGS", n_sky)
    print("COVER_PIECES", len(COVER), "DECOR_PLACED", len(C["Decor"].objects), "DECOR_SKIPPED", len(SKIPPED_DECOR))
    for s in SKIPPED_DECOR[:60]:
        print("  skipped", s)
    print("OBJECTS", len(bpy.data.objects), "MESHES", len(bpy.data.meshes), "MATERIALS", len(bpy.data.materials))
    print("TRIS_TOTAL", tri_count())

    bpy.ops.wm.save_as_mainfile(filepath=BLEND_PATH)
    bpy.ops.file.make_paths_relative()
    bpy.ops.wm.save_as_mainfile(filepath=BLEND_PATH)
    print("SAVED", BLEND_PATH)


main()
