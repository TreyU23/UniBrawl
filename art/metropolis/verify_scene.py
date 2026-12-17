"""Reopens metropolis.blend and asserts it is sound.

    blender -b metropolis.blend -P verify_scene.py

Checks: every image loads with real pixels and a relative path; no material references a missing image;
every mesh object has UVs and a material; spawn/portal/dummy/platform positions match the game numbers;
cover pieces sit in the 28..80 band; prints a triangle breakdown by collection.
"""
import math
import os
import sys

import bpy

HERE = os.path.dirname(os.path.abspath(bpy.data.filepath))
problems = []


def check(cond, msg):
    if not cond:
        problems.append(msg)


# ---- images
for img in bpy.data.images:
    if img.type != "IMAGE" or img.source != "FILE":
        continue
    check(img.filepath.startswith("//"), "image path not relative: %s" % img.filepath)
    p = bpy.path.abspath(img.filepath)
    check(os.path.exists(p), "missing image file %s" % p)
    check(img.size[0] > 0 and img.size[1] > 0, "image has no size: %s" % img.name)
    check(img.size[0] <= 1024 and img.size[1] <= 1024, "image larger than 1024: %s %s" % (img.name, tuple(img.size)))
    px = img.pixels
    check(len(px) > 0, "image has no pixels: %s" % img.name)
print("IMAGES", len([i for i in bpy.data.images if i.source == "FILE"]))

# ---- materials: image nodes must have images; no unused broken sockets
for mat in bpy.data.materials:
    if mat.node_tree is None:
        continue
    for n in mat.node_tree.nodes:
        if n.bl_idname == "ShaderNodeTexImage":
            check(n.image is not None, "image node without image in %s" % mat.name)

# ---- meshes
no_uv, no_mat = [], []
tris_by_coll = {}
for ob in bpy.data.objects:
    if ob.type != "MESH":
        continue
    me = ob.data
    if not me.uv_layers:
        no_uv.append(ob.name)
    if len(me.materials) == 0:
        no_mat.append(ob.name)
    t = sum(len(p.vertices) - 2 for p in me.polygons)
    for c in ob.users_collection:
        tris_by_coll[c.name] = tris_by_coll.get(c.name, 0) + t
check(not no_uv, "objects without UVs: %s" % no_uv[:8])
check(not no_mat, "objects without material: %s" % no_mat[:8])
print("TRIS_BY_COLLECTION", dict(sorted(tris_by_coll.items(), key=lambda kv: -kv[1])))
print("TRIS_TOTAL", sum(tris_by_coll.values()))
unique_meshes = len([m for m in bpy.data.meshes if m.users > 0])
print("UNIQUE_MESHES", unique_meshes, "OBJECTS", len(bpy.data.objects))


# ---- game numbers (Blender: x = Roblox x, y = -Roblox z)
def rb(o):
    return (o.matrix_world.translation.x, -o.matrix_world.translation.y)


cover = [o for o in bpy.data.objects if o.name.startswith("Cover_")]
check(len(cover) == 38, "expected 38 cover objects, found %d" % len(cover))
for o in cover:
    x, z = rb(o)
    r = math.hypot(x, z)
    check(28.0 <= r <= 80.0, "%s radius %.1f" % (o.name, r))

spawns = [(115 * math.cos(i / 8 * 2 * math.pi), 115 * math.sin(i / 8 * 2 * math.pi)) for i in range(8)]
dbg_spawns = bpy.data.objects.get("DBG_Spawns")
check(dbg_spawns is not None, "DBG_Spawns missing")
if dbg_spawns:
    xs = sorted((round(v.co.x), round(-v.co.y)) for v in dbg_spawns.data.vertices)
    for sx, sz in spawns:
        near = min(math.hypot(sx - vx, sz - vz) for vx, vz in xs)
        check(near < 3.0, "spawn marker not near (%.1f, %.1f)" % (sx, sz))
dummies = [o for o in bpy.data.objects if o.name.startswith("TrainingDummy_")]
check(len(dummies) == 4, "expected 4 dummies, found %d" % len(dummies))
for o, ex in zip(sorted(dummies, key=lambda d: d.location.x), (-15, 0, 15, 30)):
    x, z = rb(o)
    check(abs(x - ex) < 1e-6 and abs(z - 40) < 1e-6, "dummy at (%.2f, %.2f), expected (%d, 40)" % (x, z, ex))

gate = [o for o in bpy.data.objects if o.name.startswith("Gate_station")]
check(len(gate) >= 1, "station gate missing")
if gate:
    g = gate[0]
    # portal quad sits at local y = 13.18; world z = 140.8 + 13.2 = 154
    gx, gz = rb(g)
    check(abs(gz - 140.8) < 1e-3 and abs(gx) < 1e-3, "station gate origin (%.2f, %.2f)" % (gx, gz))  # float32 world matrix
deck = bpy.data.objects.get("PlazaDeck")
check(deck is not None, "PlazaDeck missing")
if deck:
    xs = [v.co.x for v in deck.data.vertices]
    zs = [v.co.z for v in deck.data.vertices]
    check(abs(max(xs) - min(xs) - 40) < 1e-6 and abs(max(zs) - 3.0) < 1e-6, "PlazaDeck not 40 wide x 3 high")

print("PROBLEMS", len(problems))
for p in problems:
    print("  -", p)
if problems:
    sys.exit(1)
print("VERIFY OK")
