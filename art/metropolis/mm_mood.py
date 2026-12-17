"""Time-of-day moods: sky, haze, lit windows, lamp/sign glow and light energies.

Used by build_metropolis.py (default mood is saved in the .blend) and render_shots.py (switches mood per shot).
"""
import math

import bpy

# 'win','lamp','sign','ground','portal','fire','dbg' are the glow categories (MoodGlow node labels).
MOODS = {
    "golden": dict(
        # sun_rot: 0 = sun toward Blender +Y, 90 = toward +X (calibrated with a panoramic probe)
        sun_elev=20.0, sun_rot=212.0, sun_intensity=1.0, air=1.0, dust=3.0, ozone=1.0,
        bg=1.0, haze=0.0009, exposure=0.0, light=0.10,
        win=0.04, lamp=0.10, sign=0.35, ground=0.25, portal=1.0, fire=1.0, dbg=1.0,
    ),
    "blue": dict(
        sun_elev=-5.5, sun_rot=215.0, sun_intensity=1.0, air=1.0, dust=1.0, ozone=1.0,
        bg=1.0, haze=0.0013, exposure=0.6, light=1.0,
        win=1.0, lamp=1.0, sign=1.0, ground=1.0, portal=1.0, fire=1.0, dbg=1.0,
    ),
}


def setup_world(scene):
    w = bpy.data.worlds.new("MetropolisSky")
    w.use_nodes = True
    nt = w.node_tree
    nt.nodes.clear()
    sky = nt.nodes.new("ShaderNodeTexSky")
    sky.name = "Sky"
    sky.sky_type = "MULTIPLE_SCATTERING"
    sky.sun_disc = True
    sky.sun_size = math.radians(0.6)
    bg = nt.nodes.new("ShaderNodeBackground")
    bg.name = "Bg"
    out = nt.nodes.new("ShaderNodeOutputWorld")
    nt.links.new(sky.outputs["Color"], bg.inputs["Color"])
    nt.links.new(bg.outputs["Background"], out.inputs["Surface"])
    # NOTE: a world volume (haze) was tried and removed - in Cycles it swallowed nearly all light here.
    scene.world = w
    return w


def apply_mood(scene, name):
    m = MOODS[name]
    sky = scene.world.node_tree.nodes["Sky"]
    sky.sun_elevation = math.radians(m["sun_elev"])
    sky.sun_rotation = math.radians(m["sun_rot"])
    sky.sun_intensity = m["sun_intensity"]
    sky.air_density = m["air"]
    sky.aerosol_density = m["dust"]
    sky.ozone_density = m["ozone"]
    scene.world.node_tree.nodes["Bg"].inputs["Strength"].default_value = m["bg"]
    scene.view_settings.exposure = m["exposure"]
    n_glow = 0
    for mat in bpy.data.materials:
        if mat.node_tree is None:
            continue
        for node in mat.node_tree.nodes:
            if node.name.startswith("MoodGlow"):
                node.outputs[0].default_value = m[node.label]
                n_glow += 1
    n_lights = 0
    for ob in bpy.data.objects:
        if ob.type == "LIGHT" and "base_energy" in ob:
            ob.data.energy = ob["base_energy"] * (m["light"] if ob.get("mood_scaled", True) else 1.0)
            n_lights += 1
    scene["mood"] = name
    return n_glow, n_lights
