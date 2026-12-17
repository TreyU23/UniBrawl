"""Prop builders for the Metropolis concept. Every function returns an un-built MB (mesh builder)
with its origin at ground level, centred on its footprint, long axis along local +X.

Sizes are in studs and match Roblox scale (an avatar is ~5 studs tall)."""
import math
import random

from mm_lib import MB

PI = math.pi


# ----------------------------------------------------------------------------- vehicles
def car(paint, L=12.0, W=6.0, taxi=False, name="Car"):
    mb = MB(name)
    mb.bevel = 0.14
    mb.box((0, 0, 1.75), (L, W, 2.1), paint)                                  # lower body
    mb.box((L * 0.30, 0, 2.55), (L * 0.40, W * 0.96, 0.7), paint)             # hood
    mb.box((-L * 0.34, 0, 2.55), (L * 0.28, W * 0.96, 0.7), paint)            # trunk
    mb.box((L / 2 - 0.15, 0, 1.0), (0.55, W * 0.98, 0.8), "M_DarkMetal")      # front bumper
    mb.box((-L / 2 + 0.15, 0, 1.0), (0.55, W * 0.98, 0.8), "M_DarkMetal")     # rear bumper
    mb.box((-0.5, 0, 3.75), (L * 0.46, W * 0.88, 1.5), "M_Glass")             # cabin glass
    mb.box((-0.5, 0, 4.62), (L * 0.46 + 0.5, W * 0.9, 0.34), paint)           # roof
    for sx in (-1, 1):
        for sy in (-1, 1):
            x, y = sx * L * 0.31, sy * (W / 2 - 0.25)
            mb.cyl((x, y, 1.1), 1.1, 1.1, 0.9, "M_Rubber", seg=16, rot=(PI / 2, 0, 0))
            mb.cyl((x, y + sy * 0.05, 1.1), 0.6, 0.6, 0.92, "M_Steel", seg=12, rot=(PI / 2, 0, 0))
    for sy in (-1, 1):
        mb.box((L / 2 + 0.02, sy * W * 0.32, 2.2), (0.14, 1.2, 0.55), "M_HeadGlow")
        mb.box((-L / 2 - 0.02, sy * W * 0.32, 2.2), (0.14, 1.2, 0.5), "M_TailGlow")
    if taxi:
        mb.box((-0.5, 0, 5.0), (1.9, 0.9, 0.5), "M_HeadGlow")
        mb.box((-0.5, 0, 1.78), (L * 0.5, W * 1.0 + 0.02, 0.2), "M_DarkMetal")  # taxi stripe
    return mb


def bus(paint="M_BusTeal", name="Bus"):
    L, W = 30.0, 8.0
    mb = MB(name)
    mb.bevel = 0.2
    mb.box((0, 0, 4.3), (L, W, 6.6), paint)
    mb.box((0, 0, 5.75), (L - 1.2, W + 0.06, 2.3), "M_Glass")                 # window band
    mb.box((L / 2 + 0.02, 0, 5.4), (0.12, W - 1.0, 3.2), "M_Glass")           # windscreen
    mb.box((0, 0, 2.6), (L + 0.1, W + 0.08, 0.5), "M_Gold")                   # gold waist line
    mb.box((0, 0, 7.75), (L - 0.4, W - 0.6, 0.3), "M_DarkMetal")              # roof unit
    for x in (-10.0, 8.5, 11.5):
        for sy in (-1, 1):
            mb.cyl((x, sy * (W / 2 - 0.3), 1.3), 1.3, 1.3, 1.0, "M_Rubber", seg=16, rot=(PI / 2, 0, 0))
            mb.cyl((x, sy * (W / 2 - 0.25), 1.3), 0.7, 0.7, 1.02, "M_Steel", seg=12, rot=(PI / 2, 0, 0))
    mb.box((L / 2 + 0.03, 0, 7.4), (0.12, 3.6, 0.8), "M_LampGlow")             # destination board
    for sy in (-1, 1):
        mb.box((L / 2 + 0.02, sy * (W * 0.36), 1.9), (0.14, 1.1, 0.6), "M_HeadGlow")
    return mb


def van(paint="M_CarWhite", name="Van"):
    L, W = 14.0, 6.5
    mb = MB(name)
    mb.bevel = 0.18
    mb.box((-1.0, 0, 3.9), (L * 0.72, W, 5.2), paint)                         # cargo box
    mb.box((L * 0.34, 0, 2.7), (L * 0.32, W * 0.98, 2.9), paint)              # cab
    mb.box((L * 0.34 + 0.3, 0, 4.2), (L * 0.2, W * 0.9, 1.5), "M_Glass")
    mb.box((L / 2 - 0.1, 0, 1.0), (0.5, W, 0.8), "M_DarkMetal")
    mb.box((-L / 2 + 0.1, 0, 1.0), (0.5, W, 0.8), "M_DarkMetal")
    mb.box((-1.0, 0, 6.55), (L * 0.7, W - 0.6, 0.35), "M_DarkMetal")
    for sx in (-1, 1):
        for sy in (-1, 1):
            mb.cyl((sx * L * 0.3, sy * (W / 2 - 0.2), 1.15), 1.15, 1.15, 0.9, "M_Rubber", seg=16, rot=(PI / 2, 0, 0))
            mb.cyl((sx * L * 0.3, sy * (W / 2 - 0.15), 1.15), 0.6, 0.6, 0.92, "M_Steel", seg=12, rot=(PI / 2, 0, 0))
    for sy in (-1, 1):
        mb.box((L / 2 + 0.02, sy * W * 0.3, 2.1), (0.14, 1.2, 0.55), "M_HeadGlow")
        mb.box((-L / 2 + 0.0, sy * W * 0.3, 2.4), (0.12, 0.8, 0.9), "M_TailGlow")
    mb.box((-1.0, W / 2 + 0.01, 4.4), (L * 0.5, 0.05, 1.6), "M_Awn_Teal")      # side livery panel
    return mb


def food_truck(name="FoodTruck"):
    L, W = 14.0, 6.5
    mb = MB(name)
    mb.bevel = 0.18
    mb.box((-1.2, 0, 4.1), (L * 0.7, W, 5.6), "M_Awn_Gold")
    mb.box((L * 0.33, 0, 2.7), (L * 0.3, W * 0.98, 2.8), "M_CarRed")
    mb.box((L * 0.33 + 0.3, 0, 4.2), (L * 0.2, W * 0.9, 1.4), "M_Glass")
    mb.box((-1.2, -W / 2 - 0.02, 4.4), (5.6, 0.12, 2.0), "M_LampGlow")           # serving window (glows)
    mb.box((-1.2, -W / 2 - 0.8, 3.45), (6.0, 1.5, 0.2), "M_Wood")               # counter shelf
    mb.box((-1.2, -W / 2 - 0.8, 6.0), (7.2, 1.9, 0.18), "M_Awn_Red", rotx=0.28)  # awning over the window
    mb.box((-1.2, 0, 7.05), (L * 0.68, W - 0.6, 0.3), "M_DarkMetal")
    mb.box((-3.0, 1.0, 7.5), (1.6, 1.2, 0.7), "M_Steel")
    for sx in (-1, 1):
        for sy in (-1, 1):
            mb.cyl((sx * L * 0.3, sy * (W / 2 - 0.2), 1.15), 1.15, 1.15, 0.9, "M_Rubber", seg=16, rot=(PI / 2, 0, 0))
            mb.cyl((sx * L * 0.3, sy * (W / 2 - 0.15), 1.15), 0.6, 0.6, 0.92, "M_Steel", seg=12, rot=(PI / 2, 0, 0))
    for sy in (-1, 1):
        mb.box((L / 2 + 0.02, sy * W * 0.3, 2.1), (0.14, 1.2, 0.55), "M_HeadGlow")
    return mb


# ----------------------------------------------------------------------------- hard cover
def container(mat, name="Container"):
    mb = MB(name)
    mb.bevel = 0.12
    mb.box((0, 0, 4.25), (20, 8, 8.5), mat)
    mb.box((10.02, 0, 4.25), (0.08, 7.6, 8.1), "M_Steel")
    for dy in (-2.6, -0.9, 0.9, 2.6):
        mb.cyl((10.12, dy, 4.25), 0.14, 0.14, 7.8, "M_DarkMetal", seg=8)
    mb.box((-10.0, 0, 4.25), (0.08, 7.6, 8.1), "M_Steel")
    for sy in (-1, 1):
        mb.box((0, sy * 4.02, 8.3), (20.1, 0.18, 0.4), "M_DarkMetal")
        mb.box((0, sy * 4.02, 0.2), (20.1, 0.18, 0.4), "M_DarkMetal")
    return mb


def crate(name="Crate"):
    mb = MB(name)
    mb.bevel = 0.1
    mb.box((0, 0, 3.0), (6, 6, 6), "M_Wood")
    for sx in (-1, 1):
        for sy in (-1, 1):
            mb.box((sx * 2.8, sy * 2.8, 3.0), (0.5, 0.5, 6.06), "M_WoodDark")
    mb.box((0, 0, 3.0), (6.06, 6.06, 0.5), "M_WoodDark")
    # side bands sit clear of the crate's top/bottom planes (coplanar faces rendered black)
    mb.box((0, 0, 0.45), (6.06, 6.06, 0.5), "M_WoodDark")
    mb.box((0, 0, 5.6), (6.06, 6.06, 0.5), "M_WoodDark")
    return mb


def jersey_barrier(hazard=False, name="Barrier"):
    mb = MB(name)
    prof = [(-0.9, 0), (0.9, 0), (0.9, 0.7), (0.36, 1.6), (0.3, 3.0), (-0.3, 3.0), (-0.36, 1.6), (-0.9, 0.7)]
    mb.prism(prof, 8.0, "M_Concrete", origin=(0, 0, 0), axis="x")
    mb.box((0, 0, 2.62), (8.02, 0.7, 0.5), "M_Hazard" if hazard else "M_PaintYellow2")
    return mb


def hedge(name="Hedge"):
    mb = MB(name)
    mb.bevel = 0.55
    mb.box((0, 0, 2.0), (12, 3, 4), "M_Foliage")
    mb.box((0, 0, 0.3), (12.4, 3.4, 0.6), "M_Concrete")
    return mb


def planter(name="Planter"):
    mb = MB(name)
    mb.bevel = 0.12
    mb.box((0, 0, 1.2), (8, 4, 2.4), "M_Trim")
    mb.box((0, 0, 2.35), (7.4, 3.4, 0.2), "M_Soil")
    rng = random.Random(3)
    for i in range(3):
        mb.ico((-2.6 + i * 2.6, 0, 3.3), 1.45, "M_Bush", 2, jitter=0.5, rng=rng)
    mb.box((0, 0, 2.5), (8.2, 4.2, 0.22), "M_Gold")
    return mb


def fountain(name="Fountain"):
    mb = MB(name)
    mb.cyl((0, 0, 0.6), 7.0, 7.0, 1.2, "M_Trim", seg=40)
    mb.cyl((0, 0, 1.0), 6.2, 6.2, 0.1, "M_Water", seg=40)
    mb.torus((0, 0, 1.2), 6.9, 0.26, "M_Gold", major=48, minor=8)
    mb.cyl((0, 0, 2.0), 1.5, 1.2, 2.0, "M_Trim", seg=24)
    mb.cyl((0, 0, 3.4), 3.0, 1.3, 0.9, "M_Trim", seg=32)
    mb.cyl((0, 0, 3.9), 2.7, 2.7, 0.12, "M_Water", seg=32)
    mb.cyl((0, 0, 4.2), 0.6, 0.18, 2.2, "M_Gold", seg=12)
    mb.sphere((0, 0, 5.5), 0.42, "M_LampGlow", seg=12, rings=8)
    return mb


def tree(seed=1, name="Tree"):
    rng = random.Random(seed)
    mb = MB(name)
    mb.smooth_angle = 50
    mb.cyl((0, 0, 3.2), 0.85, 0.5, 6.4, "M_Bark", seg=10)
    for i, (dx, dy, dz, r) in enumerate([(0, 0, 10.6, 4.6), (2.6, 0.8, 9.4, 3.5), (-2.4, -1.2, 9.6, 3.6), (0.4, 2.2, 12.8, 3.2)]):
        mb.ico((dx, dy, dz), r, "M_Foliage", 2, jitter=0.35, rng=rng)
    return mb


def bench(name="Bench"):
    mb = MB(name)
    mb.box((0, 0, 1.3), (4.4, 1.3, 0.25), "M_Wood")
    mb.box((0, 0.55, 2.2), (4.4, 0.2, 1.2), "M_Wood")
    for sx in (-1, 1):
        mb.box((sx * 1.9, 0, 0.65), (0.25, 1.1, 1.3), "M_DarkMetal")
    return mb


def stall(awning="M_Awn_Red", name="Stall"):
    mb = MB(name)
    mb.bevel = 0.08
    mb.box((0, -1.1, 1.6), (8, 3.0, 3.2), "M_Wood")
    mb.box((0, -1.1, 3.3), (8.4, 3.4, 0.2), "M_Trim")
    for sx in (-1, 1):
        for sy in (-1, 1):
            mb.cyl((sx * 3.9, sy * 2.6 - 0.2, 3.9), 0.16, 0.16, 7.2, "M_Steel", seg=8)
    mb.box((0, -0.2, 6.9), (9.0, 7.0, 0.22), awning, rotx=0.16)
    rng = random.Random(11)
    cols = ["M_CarRed", "M_Awn_Gold", "M_Foliage", "M_CarRed", "M_Awn_Gold"]
    for i in range(5):
        mb.box((-3.2 + i * 1.6, -1.6, 3.75), (1.1, 1.1, 0.7), cols[i])
    return mb


def newsstand(name="Newsstand"):
    mb = MB(name)
    mb.bevel = 0.1
    mb.box((0, 0, 2.4), (4.4, 3.4, 4.8), "M_Kiosk")
    mb.box((0, -1.72, 2.8), (3.4, 0.08, 2.0), "M_LampGlow")
    mb.box((0, 0, 5.05), (5.4, 4.4, 0.45), "M_Gold")
    mb.box((0, 0, 5.45), (3.0, 2.6, 0.5), "M_DarkMetal")
    mb.box((0, -1.74, 1.0), (4.2, 0.14, 1.2), "M_Trim")
    return mb


def bus_shelter(name="BusShelter"):
    mb = MB(name)
    mb.bevel = 0.06
    mb.box((0, 1.4, 2.6), (11, 0.16, 5.0), "M_Glass")
    for sx in (-5.5, 0, 5.5):
        mb.box((sx, 1.4, 2.6), (0.3, 0.3, 5.2), "M_DarkMetal")
    mb.box((0, 0.0, 5.3), (12, 3.6, 0.35), "M_DarkMetal")
    mb.box((0, 0.0, 5.55), (12, 3.6, 0.12), "M_Gold")
    mb.box((3.0, 1.2, 3.0), (3.6, 0.16, 4.6), "M_LampGlow")                       # lit ad panel
    mb.box((-1.2, 0.2, 1.3), (5.0, 1.2, 0.25), "M_Wood")
    return mb


def barrel_fire(name="BarrelFire"):
    mb = MB(name)
    mb.cyl((0, 0, 1.7), 1.45, 1.45, 3.4, "M_Rust", seg=16)
    mb.cyl((0, 0, 3.42), 1.4, 1.4, 0.08, "M_Fire", seg=16)
    mb.cyl((0, 0, 4.4), 1.1, 0.0, 2.2, "M_Fire", seg=10)
    mb.torus((0, 0, 0.9), 1.45, 0.08, "M_DarkMetal", major=24, minor=6)
    mb.torus((0, 0, 2.6), 1.45, 0.08, "M_DarkMetal", major=24, minor=6)
    return mb


def rubble(seed=5, name="Rubble"):
    rng = random.Random(seed)
    mb = MB(name)
    mb.bevel = 0.1
    for i in range(14):
        a = rng.random() * 2 * PI
        r = rng.random() * 3.0
        s = (1.2 + rng.random() * 2.4, 1.0 + rng.random() * 2.2, 0.8 + rng.random() * 1.6)
        z = 0.4 + s[2] / 2 + (1.0 - r / 3.0) * 0.9
        mb.box((math.cos(a) * r, math.sin(a) * r, z), s, "M_Concrete", rotz=rng.random() * PI, rotx=rng.random() * 0.4, roty=rng.random() * 0.4)
    for i in range(5):
        a = rng.random() * 2 * PI
        mb.cyl((math.cos(a) * 1.5, math.sin(a) * 1.5, 2.6), 0.07, 0.07, 3.0 + rng.random() * 1.5, "M_Rust", seg=6, rot=(rng.random() * 0.5, rng.random() * 0.5, 0))
    mb.box((0, 0, 0.1), (9, 8, 0.2), "M_Concrete")
    return mb


def dumpster(name="Dumpster"):
    mb = MB(name)
    mb.bevel = 0.12
    mb.box((0, 0, 2.2), (7, 4, 3.8), "M_DumpGreen")
    mb.box((0, 0, 4.2), (7.3, 4.3, 0.3), "M_DarkMetal")
    for sx in (-1, 1):
        for sy in (-1, 1):
            mb.cyl((sx * 3.0, sy * 1.6, 0.3), 0.3, 0.3, 0.3, "M_Rubber", seg=8)
    return mb


def scaffold(name="Scaffold"):
    mb = MB(name)
    levels = [0.0, 6.5, 13.0, 19.5]
    xs = [-3.8, 3.8]
    for x in xs:
        for y in xs:
            mb.cyl((x, y, 10.0), 0.2, 0.2, 20.0, "M_Steel", seg=8)
    for z in levels[1:]:
        mb.box((0, 0, z), (8.2, 8.2, 0.3), "M_Wood")
        for x in xs:
            mb.cyl((x, 0, z + 1.0), 0.1, 0.1, 8.0, "M_Steel", seg=6, rot=(PI / 2, 0, 0))
        for y in xs:
            mb.cyl((0, y, z + 1.0), 0.1, 0.1, 8.0, "M_Steel", seg=6, rot=(0, PI / 2, 0))
    for z0 in (0.0, 6.5, 13.0):
        mb.box((0, -3.8, z0 + 3.25), (0.2, 0.12, 8.3), "M_Steel", roty=0.62)
        mb.box((0, 3.8, z0 + 3.25), (0.2, 0.12, 8.3), "M_Steel", roty=-0.62)
    mb.box((0, 0, 0.12), (8.6, 8.6, 0.24), "M_Concrete")
    # hanging tarp
    mb.box((0, 4.0, 15.5), (7.4, 0.06, 6.5), "M_Awn_Teal")
    return mb


def cement_mixer(name="Mixer"):
    mb = MB(name)
    mb.bevel = 0.06
    mb.box((0, 0, 0.9), (4.6, 2.8, 0.5), "M_Hazard")
    for sx in (-1, 1):
        mb.cyl((sx * 1.7, 0, 0.6), 0.6, 0.6, 0.6, "M_Rubber", seg=12, rot=(PI / 2, 0, 0))
    mb.cyl((0, 0, 2.9), 1.6, 0.8, 3.0, "M_Awn_Gold", seg=16, rot=(0, 0.45, 0))
    mb.box((-1.2, 0, 1.7), (0.4, 0.4, 1.6), "M_Steel")
    return mb


def pallet_stack(name="Pallets"):
    mb = MB(name)
    for i in range(3):
        mb.box((0, 0, 0.35 + i * 0.7), (4.4, 4.4, 0.6), "M_Wood")
    mb.box((0, 0, 2.4), (3.8, 3.8, 1.4), "M_Concrete")
    return mb


def lamp(name="Lamp"):
    mb = MB(name)
    mb.smooth_angle = 40
    mb.box((0, 0, 0.7), (1.3, 1.3, 1.4), "M_DarkMetal")
    mb.cyl((0, 0, 7.4), 0.34, 0.24, 12.0, "M_DarkMetal", seg=10)
    mb.box((0, 0, 13.4), (7.0, 0.4, 0.4), "M_Gold")
    for sx in (-1, 1):
        mb.sphere((sx * 3.3, 0, 12.8), 0.85, "M_LampGlow", seg=12, rings=8)
        mb.cyl((sx * 3.3, 0, 13.7), 0.9, 0.2, 0.4, "M_Gold", seg=10)
    mb.torus((0, 0, 2.0), 0.4, 0.1, "M_Gold", major=14, minor=6)
    return mb


def hydrant(name="Hydrant"):
    mb = MB(name)
    mb.smooth_angle = 40
    mb.cyl((0, 0, 1.2), 0.55, 0.5, 2.4, "M_CarRed", seg=10)
    mb.sphere((0, 0, 2.5), 0.55, "M_CarRed", seg=10, rings=6)
    mb.cyl((0.6, 0, 1.6), 0.22, 0.22, 0.5, "M_Gold", seg=8, rot=(0, PI / 2, 0))
    mb.cyl((-0.6, 0, 1.6), 0.22, 0.22, 0.5, "M_Gold", seg=8, rot=(0, PI / 2, 0))
    return mb


def trash_bin(name="Bin"):
    mb = MB(name)
    mb.cyl((0, 0, 1.2), 0.9, 0.8, 2.4, "M_DarkMetal", seg=12)
    mb.cyl((0, 0, 2.5), 1.0, 1.0, 0.2, "M_Gold", seg=12)
    return mb


def cone(name="Cone"):
    mb = MB(name)
    mb.cyl((0, 0, 0.1), 0.9, 0.9, 0.2, "M_DarkMetal", seg=4)
    mb.cyl((0, 0, 1.1), 0.62, 0.12, 1.8, "M_ConeOrange", seg=12)
    return mb


def umbrella_table(awning="M_Awn_Teal", name="Umbrella"):
    mb = MB(name)
    mb.cyl((0, 0, 1.4), 1.3, 1.3, 0.14, "M_Gold", seg=16)
    mb.cyl((0, 0, 0.7), 0.12, 0.12, 1.4, "M_DarkMetal", seg=6)
    mb.cyl((0, 0, 3.2), 0.1, 0.1, 6.4, "M_Steel", seg=6)
    mb.cyl((0, 0, 6.2), 4.2, 0.25, 1.2, awning, seg=12)
    for ox, oy in ((2.2, 0), (-2.2, 0), (0, 2.2), (0, -2.2)):
        mb.cyl((ox, oy, 0.9), 0.4, 0.4, 1.8, "M_DarkMetal", seg=6)
        mb.cyl((ox, oy, 1.85), 0.7, 0.7, 0.12, "M_Wood", seg=10)
    return mb


def crane(name="Crane"):
    """Tower crane: lattice mast + jib + counter-jib. ~96 studs tall."""
    mb = MB(name)
    H = 96.0
    s = 4.0
    for x in (-s / 2, s / 2):
        for y in (-s / 2, s / 2):
            mb.box((x, y, H / 2), (0.45, 0.45, H), "M_CraneYellow")
    z = 0.0
    while z < H - 6.0:
        for sgn in (-1, 1):
            mb.box((0, sgn * s / 2, z + 3.0), (0.2, 0.2, 7.2), "M_CraneYellow", roty=sgn * 0.5)
            mb.box((sgn * s / 2, 0, z + 3.0), (0.2, 0.2, 7.2), "M_CraneYellow", rotx=sgn * 0.5)
        mb.box((0, 0, z), (s, s, 0.3), "M_CraneYellow")
        z += 6.0
    mb.box((0, 0, H + 1.0), (6, 6, 2.2), "M_CraneYellow")                          # slewing unit
    mb.box((8, 0, H + 3.2), (44, 1.8, 1.8), "M_CraneYellow")                       # jib
    mb.box((-9, 0, H + 3.2), (14, 1.8, 1.8), "M_CraneYellow")                      # counter jib
    mb.box((-14, 0, H + 1.4), (4.0, 3.2, 3.0), "M_Concrete")                       # counterweight
    mb.box((0, 0, H + 8.2), (0.5, 0.5, 9.0), "M_CraneYellow")                       # cathead
    mb.cyl((24, 0, H - 12.0), 0.06, 0.06, 28.0, "M_DarkMetal", seg=4)               # hoist cable
    mb.box((24, 0, H - 26.5), (2.4, 1.6, 1.2), "M_CraneYellow")                     # hook block
    mb.sphere((0, 0, H + 13.0), 0.4, "M_Fire", seg=8, rings=6)                      # aircraft warning light
    return mb


# ----------------------------------------------------------------------------- characters
def blocky_figure(shirt="M_FigShirt", pants="M_FigPants", name="Figure", arms_up=False):
    """Classic blocky avatar proportions (R6-style, 5 studs tall) - used purely for scale."""
    mb = MB(name)
    mb.box((-0.5, 0, 1.0), (0.98, 0.98, 2.0), pants)
    mb.box((0.5, 0, 1.0), (0.98, 0.98, 2.0), pants)
    mb.box((0, 0, 3.0), (2.0, 1.0, 2.0), shirt)
    if arms_up:
        mb.box((-1.55, 0, 3.55), (0.98, 0.98, 2.0), "M_FigSkin", roty=0.5)
        mb.box((1.55, 0, 3.55), (0.98, 0.98, 2.0), "M_FigSkin", roty=-0.5)
    else:
        mb.box((-1.5, 0, 3.0), (0.98, 0.98, 2.0), "M_FigSkin")
        mb.box((1.5, 0, 3.0), (0.98, 0.98, 2.0), "M_FigSkin")
    mb.box((0, 0, 4.5), (1.1, 1.0, 1.0), "M_FigSkin")
    mb.bevel = 0.04
    return mb


def training_dummy(name="TrainingDummy"):
    """Matches WorldService.buildDummy proportions (legs 2x2x1 @y1, torso 2x2x1 @y3, ball head r0.8 @y4.8)
    with a target on the chest and a mounting base."""
    mb = MB(name)
    mb.bevel = 0.06
    mb.cyl((0, 0, 0.1), 1.7, 1.7, 0.2, "M_DarkMetal", seg=20)
    mb.box((0, 0, 1.0), (2.0, 1.0, 1.8), "M_DummyLegs")
    mb.box((0, 0, 3.0), (2.0, 1.0, 2.0), "M_DummyBody")
    mb.sphere((0, 0, 4.8), 0.8, "M_DummyHead", seg=14, rings=10)
    for sx in (-1, 1):
        mb.box((sx * 1.35, 0, 3.1), (0.7, 0.7, 1.7), "M_DummyBody")
    # target rings on the chest, facing local -Y
    mb.cyl((0, -0.52, 3.1), 0.8, 0.8, 0.06, "M_TargetWhite", seg=20, rot=(PI / 2, 0, 0))
    mb.cyl((0, -0.56, 3.1), 0.55, 0.55, 0.06, "M_CarRed", seg=20, rot=(PI / 2, 0, 0))
    mb.cyl((0, -0.6, 3.1), 0.26, 0.26, 0.06, "M_TargetWhite", seg=16, rot=(PI / 2, 0, 0))
    return mb
