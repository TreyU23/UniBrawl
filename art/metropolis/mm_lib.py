"""Shared helpers for the Metropolis concept scene: coordinates, materials, mesh builder.

Coordinate convention (stated once, used everywhere):
    1 Blender unit = 1 Roblox stud.
    Roblox (x, y_up, z)  ->  Blender (x, -z, y_up)         [function R()]
    i.e. Blender +X = Roblox +X, Blender +Z = up, Blender -Y = Roblox +Z.
    So on a top-down render (Blender +Y is the top of the image) Roblox +Z (where the exit portal is)
    points DOWN the image and Roblox +X points RIGHT. glTF export (Y-up) maps straight back to Roblox.
"""
import math
import os
import random

import bmesh
import bpy
from mathutils import Matrix, Vector

HERE = os.path.dirname(os.path.abspath(__file__))
TEXDIR = os.path.join(HERE, "textures")


def R(x, z, h=0.0):
    """Roblox ground coords (x, z) + height -> Blender Vector."""
    return Vector((x, -z, h))


# --------------------------------------------------------------------------------------- materials
TILES = {}  # material name -> (u studs per texture repeat, v studs per texture repeat)
MATS = {}
_IMGS = {}


def load_img(fname, srgb=True):
    key = (fname, srgb)
    if key in _IMGS:
        return _IMGS[key]
    path = os.path.join(TEXDIR, fname)
    assert os.path.exists(path), "missing texture " + path
    img = bpy.data.images.load(path, check_existing=True)
    img.colorspace_settings.name = "sRGB" if srgb else "Non-Color"
    img.alpha_mode = "STRAIGHT"
    _IMGS[key] = img
    return img


class NB:
    """Tiny node-graph builder around a Principled BSDF."""

    def __init__(self, name, tile=(8.0, 8.0)):
        assert name not in MATS, "duplicate material " + name
        self.mat = bpy.data.materials.new(name)
        self.mat.use_nodes = True
        self.nt = self.mat.node_tree
        self.nodes = self.nt.nodes
        self.links = self.nt.links
        self.nodes.clear()
        self.out = self.nodes.new("ShaderNodeOutputMaterial")
        self.bsdf = self.nodes.new("ShaderNodeBsdfPrincipled")
        self.links.new(self.bsdf.outputs["BSDF"], self.out.inputs["Surface"])
        TILES[name] = tile
        MATS[name] = self.mat

    def inp(self, name):
        return self.bsdf.inputs[name]  # KeyError (loud) if Blender renamed a socket

    def set(self, name, value):
        self.inp(name).default_value = value
        return self

    def img(self, fname, srgb=True, interp="Linear", ext="REPEAT"):
        n = self.nodes.new("ShaderNodeTexImage")
        n.image = load_img(fname, srgb)
        n.interpolation = interp
        n.extension = ext
        return n

    def new(self, idname, **kw):
        n = self.nodes.new(idname)
        for k, v in kw.items():
            setattr(n, k, v)
        return n

    def link(self, out, inp):
        self.links.new(out, inp)

    def mix_rgb(self, a, b, fac, blend="MULTIPLY"):
        n = self.nodes.new("ShaderNodeMix")
        n.data_type = "RGBA"
        n.blend_type = blend
        n.inputs[0].default_value = fac
        for idx, src in ((6, a), (7, b)):
            if isinstance(src, bpy.types.NodeSocket):
                self.link(src, n.inputs[idx])
            else:
                n.inputs[idx].default_value = src
        return n.outputs[2]

    def map_range(self, value_out, lo, hi):
        n = self.nodes.new("ShaderNodeMapRange")
        self.link(value_out, n.inputs[0])
        n.inputs[1].default_value = 0.0
        n.inputs[2].default_value = 1.0
        n.inputs[3].default_value = lo
        n.inputs[4].default_value = hi
        return n.outputs[0]

    def glow(self, color, strength, label="lamp"):
        """Emission driven by a mood multiplier (Value node named MoodGlow, labelled by category)."""
        v = self.nodes.new("ShaderNodeValue")
        v.name = "MoodGlow"
        v.label = label
        v.outputs[0].default_value = 1.0
        m = self.nodes.new("ShaderNodeMath")
        m.operation = "MULTIPLY"
        m.inputs[1].default_value = strength
        self.link(v.outputs[0], m.inputs[0])
        if isinstance(color, bpy.types.NodeSocket):
            self.link(color, self.inp("Emission Color"))
        else:
            self.set("Emission Color", color)
        self.link(m.outputs[0], self.inp("Emission Strength"))

    def bump(self, height_out, strength=0.2, distance=0.05):
        b = self.nodes.new("ShaderNodeBump")
        b.inputs["Strength"].default_value = strength
        b.inputs["Distance"].default_value = distance
        self.link(height_out, b.inputs["Height"])
        self.link(b.outputs["Normal"], self.inp("Normal"))


def hexc(h, a=1.0):
    return (((h >> 16) & 255) / 255.0, ((h >> 8) & 255) / 255.0, (h & 255) / 255.0, a)


def srgb_to_lin(c):
    out = []
    for v in c[:3]:
        out.append(v / 12.92 if v <= 0.04045 else ((v + 0.055) / 1.055) ** 2.4)
    return tuple(out) + (c[3] if len(c) > 3 else 1.0,)


def lin(h, a=1.0):
    """Hex sRGB colour -> linear RGBA (Blender socket values are linear)."""
    return srgb_to_lin(hexc(h, a))


def m_plain(name, color_hex, rough=0.6, metal=0.0, tile=(8, 8), coat=0.0, spec=0.5):
    nb = NB(name, tile)
    nb.set("Base Color", lin(color_hex)).set("Roughness", rough).set("Metallic", metal)
    nb.set("Specular IOR Level", spec)
    if coat:
        nb.set("Coat Weight", coat).set("Coat Roughness", 0.15)
    return nb.mat


def m_tex(name, fname, tile, rough=0.7, metal=0.0, bump=0.0, bump_dist=0.05, tint=None, spec=0.5, rough_tex=None):
    """Image-textured PBR. tint: linear RGBA multiply (or None)."""
    nb = NB(name, tile)
    t = nb.img(fname)
    col = t.outputs["Color"]
    if tint is not None:
        col = nb.mix_rgb(col, tint, 1.0, "MULTIPLY")
    nb.link(col, nb.inp("Base Color"))
    nb.set("Roughness", rough).set("Metallic", metal).set("Specular IOR Level", spec)
    if bump:
        nb.bump(t.outputs["Color"], bump, bump_dist)
    return nb.mat


def m_emit(name, color_hex, strength, label="lamp", tile=(8, 8)):
    nb = NB(name, tile)
    nb.set("Base Color", lin(0x101010)).set("Roughness", 0.4)
    nb.glow(lin(color_hex), strength, label)
    return nb.mat


def m_decal(name, fname, tile, rough=0.8, tint=None, mask_from_alpha=False, wear=None):
    """Alpha-blended decal (paint, markings). wear: greyscale mask file used as alpha (white = paint)."""
    nb = NB(name, tile)
    if wear:
        w = nb.img(wear, srgb=False)
        nb.link(w.outputs["Color"], nb.inp("Alpha"))
    if fname:
        t = nb.img(fname)
        col = t.outputs["Color"]
        nb.link(col, nb.inp("Base Color"))
        if mask_from_alpha:
            nb.link(t.outputs["Alpha"], nb.inp("Alpha"))
    nb.set("Roughness", rough)
    return nb


def m_paint(name, color_hex, wear="paint_wear.png", tile=(16, 16), rough=0.65):
    nb = NB(name, tile)
    nb.set("Base Color", lin(color_hex)).set("Roughness", rough)
    w = nb.img(wear, srgb=False)
    nb.link(w.outputs["Color"], nb.inp("Alpha"))
    return nb.mat


def m_facade(name, style, tile, rough_wall=0.85, win_glow=1.8):
    """Facade with per-object tint (Object Info > Color), glass mask for roughness/metal, lit windows."""
    nb = NB(name, tile)
    base = nb.img("facade_%s.png" % style)
    emit = nb.img("facade_%s_emit.png" % style)
    mask = nb.img("facade_%s_mask.png" % style, srgb=False)
    oi = nb.new("ShaderNodeObjectInfo")
    col = nb.mix_rgb(base.outputs["Color"], oi.outputs["Color"], 1.0, "MULTIPLY")
    nb.link(col, nb.inp("Base Color"))
    nb.link(nb.map_range(mask.outputs["Color"], rough_wall, 0.06), nb.inp("Roughness"))
    nb.link(nb.map_range(mask.outputs["Color"], 0.0, 0.55), nb.inp("Metallic"))
    nb.set("Specular IOR Level", 0.6)
    nb.glow(emit.outputs["Color"], win_glow, "win")
    # bump the stone around windows: height = base luminance
    nb.bump(base.outputs["Color"], 0.25, 0.08)
    return nb.mat


# --------------------------------------------------------------------------------------- mesh builder
def _face_uv(face, loop_uv, tile):
    n = face.normal
    ax, ay, az = abs(n.x), abs(n.y), abs(n.z)
    tu, tv = tile
    for loop in face.loops:
        p = loop.vert.co
        if az >= ax and az >= ay:
            u, v = p.x / tu, p.y / tv
        elif ax >= ay:
            u, v = p.y / tu, p.z / tv
        else:
            u, v = p.x / tu, p.z / tv
        loop[loop_uv].uv = (u, v)


class MB:
    """Mesh builder: boxes / cylinders / spheres / extrusions into one object with material slots."""

    def __init__(self, name):
        self.name = name
        self.bm = bmesh.new()
        self.slots = []  # material names
        self.bevel = 0.0
        self.smooth_angle = None
        self._explicit = {}  # BMFace -> explicit UV list (decal quads)

    def slot(self, mat):
        name = mat if isinstance(mat, str) else mat.name
        assert name in MATS, "unknown material " + name
        if name not in self.slots:
            self.slots.append(name)
        return self.slots.index(name)

    # ---- low level
    def _assign(self, verts, mat, top=None, bottom=None):
        faces = set()
        for v in verts:
            for f in v.link_faces:
                faces.add(f)
        for f in faces:
            f.normal_update()
            m = mat
            if top is not None and f.normal.z > 0.9:
                m = top
            if bottom is not None and f.normal.z < -0.9:
                m = bottom
            f.material_index = self.slot(m)
        return faces

    def box(self, center, size, mat, rotz=0.0, top=None, bottom=None, rotx=0.0, roty=0.0):
        cx, cy, cz = center
        sx, sy, sz = size
        M = (
            Matrix.Translation((cx, cy, cz))
            @ Matrix.Rotation(rotz, 4, "Z")
            @ Matrix.Rotation(roty, 4, "Y")
            @ Matrix.Rotation(rotx, 4, "X")
            @ Matrix.Diagonal((sx, sy, sz, 1.0))
        )
        r = bmesh.ops.create_cube(self.bm, size=1.0, matrix=M)
        return self._assign(r["verts"], mat, top, bottom)

    def cyl(self, center, r1, r2, depth, mat, seg=20, rot=(0, 0, 0), cap=True, top=None, bottom=None):
        M = (
            Matrix.Translation(center)
            @ Matrix.Rotation(rot[2], 4, "Z")
            @ Matrix.Rotation(rot[1], 4, "Y")
            @ Matrix.Rotation(rot[0], 4, "X")
        )
        res = bmesh.ops.create_cone(
            self.bm, cap_ends=cap, cap_tris=False, segments=seg, radius1=r1, radius2=r2, depth=depth, matrix=M
        )
        return self._assign(res["verts"], mat, top, bottom)

    def sphere(self, center, radius, mat, seg=16, rings=10, scale=(1, 1, 1)):
        M = Matrix.Translation(center) @ Matrix.Diagonal((scale[0], scale[1], scale[2], 1.0))
        res = bmesh.ops.create_uvsphere(self.bm, u_segments=seg, v_segments=rings, radius=radius, matrix=M)
        return self._assign(res["verts"], mat)

    def ico(self, center, radius, mat, subdiv=2, scale=(1, 1, 1), jitter=0.0, rng=None):
        M = Matrix.Translation(center) @ Matrix.Diagonal((scale[0], scale[1], scale[2], 1.0))
        res = bmesh.ops.create_icosphere(self.bm, subdivisions=subdiv, radius=radius, matrix=M)
        if jitter and rng:
            for v in res["verts"]:
                d = (v.co - Vector(center))
                d.normalize()
                v.co += d * radius * jitter * (rng.random() - 0.5)
        return self._assign(res["verts"], mat)

    def torus(self, center, R_, r_, mat, major=40, minor=10, rot=(0, 0, 0)):
        M = (
            Matrix.Translation(center)
            @ Matrix.Rotation(rot[2], 4, "Z")
            @ Matrix.Rotation(rot[1], 4, "Y")
            @ Matrix.Rotation(rot[0], 4, "X")
        )
        verts = []
        for i in range(major):
            a = 2 * math.pi * i / major
            for j in range(minor):
                b = 2 * math.pi * j / minor
                x = (R_ + r_ * math.cos(b)) * math.cos(a)
                y = (R_ + r_ * math.cos(b)) * math.sin(a)
                z = r_ * math.sin(b)
                verts.append(self.bm.verts.new(M @ Vector((x, y, z))))
        for i in range(major):
            for j in range(minor):
                a, b = verts[i * minor + j], verts[i * minor + (j + 1) % minor]
                c, d = verts[((i + 1) % major) * minor + (j + 1) % minor], verts[((i + 1) % major) * minor + j]
                self.bm.faces.new((a, d, c, b))  # outward winding
        return self._assign(verts, mat)

    def prism(self, profile, length, mat, origin=(0, 0, 0), axis="x"):
        """Extrude a 2D (u,v) profile (list of points, counter-clockwise) along `axis` for `length`.
        axis x: profile in (y,z), extruded along +x centred at origin. axis y: profile in (x,z)."""
        ox, oy, oz = origin
        h = length / 2.0
        a_verts, b_verts = [], []
        for (u, v) in profile:
            if axis == "x":
                a_verts.append(self.bm.verts.new((ox - h, oy + u, oz + v)))
                b_verts.append(self.bm.verts.new((ox + h, oy + u, oz + v)))
            else:
                a_verts.append(self.bm.verts.new((ox + u, oy - h, oz + v)))
                b_verts.append(self.bm.verts.new((ox + u, oy + h, oz + v)))
        n = len(profile)
        fa = self.bm.faces.new(a_verts)
        fb = self.bm.faces.new(list(reversed(b_verts)))
        for i in range(n):
            j = (i + 1) % n
            self.bm.faces.new((a_verts[i], a_verts[j], b_verts[j], b_verts[i]))
        bmesh.ops.recalc_face_normals(self.bm, faces=list(self.bm.faces))
        return self._assign(a_verts + b_verts, mat)

    def quad(self, p0, p1, p2, p3, mat, uvs=((0, 0), (1, 0), (1, 1), (0, 1))):
        """Single quad with explicit UVs (decals / signs). Corners in counter-clockwise order seen from the front."""
        vs = [self.bm.verts.new(p) for p in (p0, p1, p2, p3)]
        f = self.bm.faces.new(vs)
        f.normal_update()
        f.material_index = self.slot(mat)
        self._explicit[f] = uvs
        return f

    def arch(self, cx, base_h, r_in, r_out, depth, mat, steps=24, y0=0.0):
        """Half-ring arch in the local XZ plane, thickness along +Y from y0 to y0+depth."""
        pts = []
        for i in range(steps + 1):
            a = math.pi * i / steps
            pts.append(((cx + r_in * math.cos(a), base_h + r_in * math.sin(a)), (cx + r_out * math.cos(a), base_h + r_out * math.sin(a))))
        faces = []
        for i in range(steps):
            (ia, oa), (ib, ob) = pts[i], pts[i + 1]
            def v(p, y):
                return self.bm.verts.new((p[0], y, p[1]))
            # front (y0) and back (y0+depth) bands, inner and outer surfaces
            f0 = [v(ia, y0), v(oa, y0), v(ob, y0), v(ib, y0)]
            f1 = [v(ia, y0 + depth), v(ib, y0 + depth), v(ob, y0 + depth), v(oa, y0 + depth)]
            fi = [v(ia, y0), v(ib, y0), v(ib, y0 + depth), v(ia, y0 + depth)]
            fo = [v(oa, y0), v(oa, y0 + depth), v(ob, y0 + depth), v(ob, y0)]
            for fv in (f0, f1, fi, fo):
                faces.append(self.bm.faces.new(fv))
        bmesh.ops.recalc_face_normals(self.bm, faces=list(self.bm.faces))
        for f in faces:
            f.material_index = self.slot(mat)
        return faces

    # ---- finish
    def build(self, coll, location=(0, 0, 0), rotz=0.0, color=None, bevel=None, smooth=None, mesh_share=None, rot=None):
        bm = self.bm
        bmesh.ops.recalc_face_normals(bm, faces=list(bm.faces))
        bm.normal_update()
        uv = bm.loops.layers.uv.verify()
        tiles = [TILES[s] for s in self.slots]
        for f in bm.faces:
            if f in self._explicit:
                for loop, (u, v) in zip(f.loops, self._explicit[f]):
                    loop[uv].uv = (u, v)
            else:
                _face_uv(f, uv, tiles[f.material_index])
        sm = smooth if smooth is not None else self.smooth_angle
        if sm is not None:
            for e in bm.edges:
                if len(e.link_faces) == 2:
                    ang = e.calc_face_angle(0.0)
                    e.smooth = ang < math.radians(sm)
            for f in bm.faces:
                f.smooth = True
        mesh = bpy.data.meshes.new(self.name)
        bm.to_mesh(mesh)
        bm.free()
        for s in self.slots:
            mesh.materials.append(MATS[s])
        obj = bpy.data.objects.new(self.name, mesh)
        obj.location = location
        obj.rotation_euler = rot if rot else (0, 0, rotz)
        if color is not None:
            obj.color = color
        coll.objects.link(obj)
        b = self.bevel if bevel is None else bevel
        if b:
            mod = obj.modifiers.new("Bevel", "BEVEL")
            mod.width = b
            mod.segments = 2
            mod.limit_method = "ANGLE"
            mod.angle_limit = math.radians(40)
        return obj


def link_copy(src_obj, name, coll, location, rotz=0.0, rot=None, scale=None, color=None):
    """Linked duplicate (shares mesh data) - cheap instancing that also exports well."""
    o = bpy.data.objects.new(name, src_obj.data)
    o.location = location
    o.rotation_euler = rot if rot else (0, 0, rotz)
    if scale:
        o.scale = scale
    if color is not None:
        o.color = color
    for m in src_obj.modifiers:
        if m.type == "BEVEL":
            n = o.modifiers.new("Bevel", "BEVEL")
            n.width, n.segments, n.limit_method, n.angle_limit = m.width, m.segments, m.limit_method, m.angle_limit
    coll.objects.link(o)
    return o


def new_coll(name, parent=None):
    c = bpy.data.collections.new(name)
    (parent or bpy.context.scene.collection).children.link(c)
    return c


def text_obj(text, size, mat, coll, location, rot=(math.pi / 2, 0, 0), extrude=0.15, align="CENTER", font_scale=1.0):
    """3D lettering converted to a real mesh (so it survives glTF export)."""
    cu = bpy.data.curves.new("txt_" + text[:12], "FONT")
    cu.body = text
    cu.size = size
    cu.extrude = extrude
    cu.align_x = align
    cu.align_y = "CENTER"
    tmp = bpy.data.objects.new("tmp_txt", cu)
    bpy.context.scene.collection.objects.link(tmp)
    dg = bpy.context.evaluated_depsgraph_get()
    ev = tmp.evaluated_get(dg)
    mesh = bpy.data.meshes.new_from_object(ev)
    bpy.data.objects.remove(tmp)
    bpy.data.curves.remove(cu)
    mesh.materials.append(MATS[mat if isinstance(mat, str) else mat.name])
    o = bpy.data.objects.new("Text_" + text[:12], mesh)
    o.location = location
    o.rotation_euler = rot
    coll.objects.link(o)
    return o
