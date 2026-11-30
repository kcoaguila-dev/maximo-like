"""Build assets/models/grass_tuft.glb — a stylized dark-emerald grass
tuft: 9 tapered blades fanning from a ground origin, two-tone emerald,
flat-shaded. Blender space: up +Z (exports to Godot +Y).
Run: blender --background --python tools/blender/build_grass_tuft.py
"""
import bpy
import math
import os
import random

bpy.ops.wm.read_factory_settings(use_empty=True)


def mat(name, color):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    bsdf = m.node_tree.nodes["Principled BSDF"]
    bsdf.inputs["Base Color"].default_value = (*color, 1.0)
    bsdf.inputs["Roughness"].default_value = 1.0
    return m


DARK = mat("TuftDark", (0.030, 0.100, 0.042))
MID = mat("TuftMid", (0.052, 0.165, 0.070))


def main():
    rng = random.Random(11)
    blades = []
    for i in range(9):
        ang = (i / 9.0) * math.tau + rng.uniform(-0.2, 0.2)
        r = 0.0 if i == 0 else rng.uniform(0.05, 0.15)
        h = rng.uniform(0.32, 0.52) * (1.0 - r * 0.8)
        bpy.ops.mesh.primitive_cone_add(
            vertices=5, radius1=0.034, radius2=0.002, depth=h,
            location=(math.cos(ang) * r, math.sin(ang) * r, h / 2))
        b = bpy.context.object
        b.rotation_euler = (math.sin(ang) * rng.uniform(0.10, 0.38),
                            -math.cos(ang) * rng.uniform(0.10, 0.38),
                            rng.uniform(0, math.tau))
        b.data.materials.append(DARK if i % 3 else MID)
        for p in b.data.polygons:
            p.use_smooth = False
        blades.append(b)
    bpy.ops.object.select_all(action="DESELECT")
    for b in blades:
        b.select_set(True)
    bpy.context.view_layer.objects.active = blades[0]
    bpy.ops.object.join()
    tuft = bpy.context.object
    tuft.name = "Tuft"
    out = os.path.join(os.path.dirname(os.path.abspath(__file__)),
                       "..", "..", "assets", "models", "grass_tuft.glb")
    bpy.ops.export_scene.gltf(filepath=os.path.normpath(out),
                              export_format="GLB", export_yup=True)
    print("TUFT_EXPORTED", os.path.normpath(out))


main()
