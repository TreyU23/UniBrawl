"""Renders one named shot from metropolis.blend.

    blender -b metropolis.blend -P render_shots.py -- <shot> [--res WxH] [--samples N] [--out path] [--tag name]

Shots: hero, hero_blue, street, street_blue, training, training_blue, park, layout, layout_markers
"""
import math
import os
import sys
import time

import bpy

HERE = os.path.dirname(os.path.abspath(bpy.data.filepath)) if bpy.data.filepath else os.getcwd()
sys.path.insert(0, HERE)
import mm_mood  # noqa: E402

SHOTS = {
    "hero":          dict(cam="Cam_Hero_Aerial",    mood="golden", res=(1920, 1080), markers=False),
    "hero_blue":     dict(cam="Cam_Hero_Aerial",    mood="blue",   res=(1920, 1080), markers=False),
    "street":        dict(cam="Cam_Street_Spawn",   mood="golden", res=(1920, 1080), markers=False),
    "street_blue":   dict(cam="Cam_Street_Spawn",   mood="blue",   res=(1920, 1080), markers=False),
    "training":      dict(cam="Cam_Training_Yard",  mood="golden", res=(1920, 1080), markers=False),
    "training_blue": dict(cam="Cam_Training_Yard",  mood="blue",   res=(1920, 1080), markers=False),
    "park":          dict(cam="Cam_Park_Fountain",  mood="golden", res=(1920, 1080), markers=False),
    "layout":        dict(cam="Cam_Top_Layout",     mood="golden", res=(1800, 1800), markers=False),
    "layout_markers": dict(cam="Cam_Top_Layout",    mood="golden", res=(1800, 1800), markers=True),
}

argv = sys.argv[sys.argv.index("--") + 1:]
name = argv[0]
opt = SHOTS[name]
res = opt["res"]
samples = None
out = None
i = 1
while i < len(argv):
    if argv[i] == "--res":
        w, h = argv[i + 1].lower().split("x")
        res = (int(w), int(h))
        i += 2
    elif argv[i] == "--samples":
        samples = int(argv[i + 1])
        i += 2
    elif argv[i] == "--out":
        out = argv[i + 1]
        i += 2
    else:
        raise SystemExit("unknown arg " + argv[i])

sc = bpy.context.scene
sc.camera = bpy.data.objects[opt["cam"]]
sc.render.resolution_x, sc.render.resolution_y = res
sc.render.resolution_percentage = 100
if samples:
    sc.cycles.samples = samples
ng, nl = mm_mood.apply_mood(sc, opt["mood"])
print("MOOD", opt["mood"], "glow nodes", ng, "lights", nl)
sky = sc.world.node_tree.nodes["Sky"]
print("SUN_DIRECTION", tuple(round(v, 3) for v in sky.sun_direction))
for col in bpy.data.collections:
    if col.name == "Gameplay_Markers":
        col.hide_render = not opt["markers"]
sc.render.filepath = out or os.path.join(HERE, "renders", name + ".png")
os.makedirs(os.path.dirname(sc.render.filepath), exist_ok=True)
t = time.time()
bpy.ops.render.render(write_still=True)
print("RENDER_SECONDS", round(time.time() - t, 1), "->", sc.render.filepath)
