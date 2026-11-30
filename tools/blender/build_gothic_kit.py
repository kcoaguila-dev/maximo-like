"""Build the stylized gothic prop kit -> assets/models/props/*.glb

Run headless:
  blender --background --python tools/blender/build_gothic_kit.py

Modern storybook gothic (Death's Door / Pumpkin Jack): smooth-shaded
low-poly meshes, clean silhouettes, soft material colors — no pixel
textures. Every prop: pivot at base center (0,0,0), facade toward
Blender +Y (exports to Godot -Z forward). Built in Blender coords
(x, y_depth, z_up); the glTF exporter converts to Godot Y-up.
"""
import math
import os

import bpy
from mathutils import Vector

OUT_DIR = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..",
                       "assets", "models", "props")

MATS = {}


def mat(name, color, rough=0.9, emission=None, e_strength=0.0):
    if name in MATS:
        return MATS[name]
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    bsdf = m.node_tree.nodes["Principled BSDF"]
    bsdf.inputs["Base Color"].default_value = (*color, 1.0)
    bsdf.inputs["Roughness"].default_value = rough
    if emission is not None:
        bsdf.inputs["Emission Color"].default_value = (*emission, 1.0)
        bsdf.inputs["Emission Strength"].default_value = e_strength
    MATS[name] = m
    return m


def stone():
    return mat("Stone", (0.34, 0.35, 0.40))


def stone_dark():
    return mat("StoneDark", (0.16, 0.17, 0.22))


def wood():
    return mat("Wood", (0.32, 0.22, 0.13))


def iron():
    return mat("Iron", (0.08, 0.08, 0.10), 0.6)


def bronze():
    return mat("Bronze", (0.45, 0.32, 0.14), 0.55)


def bone():
    return mat("Bone", (0.75, 0.72, 0.62))


def flame():
    return mat("Flame", (1.0, 0.55, 0.15), 0.4, (1.0, 0.45, 0.08), 1.6)


def active():
    return bpy.context.view_layer.objects.active


def finish(obj, material=None, smooth=False):
    if material is not None:
        obj.data.materials.append(material)
    if smooth:
        for p in obj.data.polygons:
            p.use_smooth = True
    return obj


def box(name, loc, scale, material=None, rot=(0, 0, 0), smooth=False):
    bpy.ops.mesh.primitive_cube_add(location=loc, rotation=rot)
    o = active()
    o.name = name
    o.scale = scale
    bpy.ops.object.transform_apply(scale=True)
    return finish(o, material, smooth)


def cyl(name, loc, radius, depth, material=None, rot=(0, 0, 0), verts=10,
        smooth=True):
    bpy.ops.mesh.primitive_cylinder_add(radius=radius, depth=depth,
                                        location=loc, rotation=rot,
                                        vertices=verts)
    o = active()
    o.name = name
    return finish(o, material, smooth)


def cone(name, loc, r1, r2, depth, material=None, rot=(0, 0, 0), verts=10,
         smooth=True):
    bpy.ops.mesh.primitive_cone_add(radius1=r1, radius2=r2, depth=depth,
                                    location=loc, rotation=rot, vertices=verts)
    o = active()
    o.name = name
    return finish(o, material, smooth)


def export(objects, filename):
    bpy.ops.object.select_all(action="DESELECT")
    for o in objects:
        o.select_set(True)
    path = os.path.join(OUT_DIR, filename)
    bpy.ops.export_scene.gltf(filepath=os.path.abspath(path),
                              export_format="GLB", use_selection=True,
                              export_apply=True)
    tris = 0
    for o in objects:
        o.data.calc_loop_triangles()
        tris += len(o.data.loop_triangles)
    print(f"KIT {filename} tris={tris}")
    for o in objects:
        bpy.data.objects.remove(o, do_unlink=True)


def clear():
    bpy.ops.wm.read_homefile(use_empty=True)
    MATS.clear()


# ---------------------------------------------------------------- props
def mausoleum():
    objs = [
        box("Base", (0, 0, 1.1), (2.3, 1.9, 1.1), stone()),
        box("RoofPrism", (0, 0, 2.75), (2.6, 2.2, 0.55), stone_dark(),
            rot=(0, 0, 0)),
        box("Door", (0, 1.86, 0.95), (0.55, 0.08, 0.95), stone_dark()),
        cyl("PillarL", (-1.7, 1.95, 1.15), 0.16, 2.3, stone()),
        cyl("PillarR", (1.7, 1.95, 1.15), 0.16, 2.3, stone()),
        box("Lintel", (0, 1.95, 2.5), (2.1, 0.35, 0.28), stone()),
        box("Step", (0, 2.15, 0.12), (1.5, 0.5, 0.12), stone()),
        cone("RoofTip", (0, 0, 3.55), 0.5, 0.05, 0.6, stone_dark()),
    ]
    # Gable: rotate a box 45 deg around Y-depth axis for the pitched cap.
    gable = box("Gable", (0, 0, 2.6), (1.85, 1.55, 0.5), stone(),
                rot=(0, math.radians(45), 0))
    objs.append(gable)
    return objs


def fence():
    objs = [box("RailT", (0, 0, 1.05), (2.0, 0.04, 0.05), iron()),
            box("RailB", (0, 0, 0.45), (2.0, 0.04, 0.05), iron())]
    for i in range(9):
        x = -1.8 + i * 0.45
        objs.append(cyl(f"Picket{i}", (x, 0, 0.65), 0.028, 1.3, iron(), verts=6))
        objs.append(cone(f"Tip{i}", (x, 0, 1.42), 0.05, 0.0, 0.24, iron(),
                         verts=6))
    return objs


def gate_pier():
    return [
        box("Pier", (0, 0, 1.0), (0.38, 0.38, 1.0), stone()),
        box("Cap", (0, 0, 2.1), (0.5, 0.5, 0.14), stone_dark()),
        cyl("Finial", (0, 0, 2.42), 0.17, 0.34, stone(), verts=8),
    ]


def dead_tree():
    trunk = cyl("Trunk", (0, 0, 1.5), 0.34, 3.0, mat("Bark", (0.13, 0.10, 0.08)),
                verts=7)
    # Taper + bend the trunk by hand for the gnarled silhouette.
    for v in trunk.data.vertices:
        t = (v.co.z + 1.5) / 3.0
        v.co.x = v.co.x * (1.0 - 0.55 * t) + 0.35 * t * t
        v.co.y = v.co.y * (1.0 - 0.55 * t)
    objs = [finish(trunk, smooth=True)]
    for name, loc, rot, ln in (
            ("BranchA", (0.45, 0, 3.1), (0, math.radians(55), 0), 1.6),
            ("BranchB", (0.2, 0.2, 3.4), (math.radians(-40), math.radians(30), 0), 1.3),
            ("BranchC", (0.55, -0.15, 2.6), (0, math.radians(80), math.radians(20)), 1.1)):
        b = cone(name, loc, 0.13, 0.02, ln, mat("Bark", (0.13, 0.10, 0.08)),
                 rot=rot, verts=6)
        objs.append(b)
    return objs


def gravestone_a():
    objs = [box("Slab", (0, 0, 0.5), (0.42, 0.11, 0.5), stone())]
    top = cyl("RoundTop", (0, 0, 1.0), 0.42, 0.22, stone(),
              rot=(math.radians(90), 0, 0))
    top.scale = (1, 1, 0.6)
    bpy.ops.object.transform_apply(scale=True)
    objs.append(top)
    objs.append(box("Base", (0, 0, 0.06), (0.55, 0.2, 0.06), stone_dark()))
    return objs


def gravestone_b():
    return [
        box("Post", (0, 0, 0.65), (0.16, 0.13, 0.65), stone()),
        box("Cross", (0, 0, 1.25), (0.48, 0.13, 0.15), stone()),
        box("Base", (0, 0, 0.06), (0.5, 0.22, 0.06), stone_dark()),
    ]


def gravestone_c():
    ob = cone("Obelisk", (0, 0, 0.85), 0.34, 0.2, 1.7, stone(), verts=4)
    ob.rotation_euler = (0, 0, math.radians(45))
    return [ob, box("Base", (0, 0, 0.08), (0.52, 0.52, 0.08), stone_dark())]


def boulder():
    bpy.ops.mesh.primitive_ico_sphere_add(subdivisions=1, radius=1.0,
                                          location=(0, 0, 0.55))
    o = active()
    o.name = "Boulder"
    import random
    random.seed(7)
    for v in o.data.vertices:
        n = 1.0 + random.uniform(-0.16, 0.16)
        v.co = Vector((v.co.x * n * 1.15, v.co.y * n, max(v.co.z * n * 0.78, -0.4)))
    moss = mat("MossRock", (0.22, 0.30, 0.16))
    return [finish(o, moss, smooth=True)]


def bridge():
    objs = [
        box("Deck", (0, 0, 1.05), (3.2, 1.9, 0.22), stone()),
        box("ParapetL", (0, -1.78, 1.45), (3.2, 0.14, 0.35), stone()),
        box("ParapetR", (0, 1.78, 1.45), (3.2, 0.14, 0.35), stone()),
    ]
    # Arch soffit: half-torus under the deck.
    bpy.ops.mesh.primitive_torus_add(major_radius=2.1, minor_radius=0.34,
                                     major_segments=12, minor_segments=6,
                                     location=(0, 0, 0.85),
                                     rotation=(0, math.radians(90), 0))
    arch = active()
    arch.name = "Arch"
    objs.append(finish(arch, stone_dark(), smooth=True))
    for sx in (-2.9, 2.9):
        objs.append(box("Post", (sx, -1.7, 1.5), (0.16, 0.16, 0.4), stone()))
        objs.append(box("Post", (sx, 1.7, 1.5), (0.16, 0.16, 0.4), stone()))
    return objs


def belfry():
    objs = [
        box("Tower", (0, 0, 3.1), (1.8, 1.6, 3.1), stone()),
        box("ArchDark", (0, 1.55, 3.6), (0.85, 0.1, 1.5), stone_dark()),
        cyl("ArchTop", (0, 1.55, 4.35), 0.85, 0.18, stone_dark(),
            rot=(math.radians(90), 0, 0)),
        cone("Bell", (0, 1.35, 3.7), 0.55, 0.18, 0.9, bronze()),
        cyl("Clock", (0, 1.62, 5.3), 0.62, 0.1, bone(),
            rot=(math.radians(90), 0, 0)),
        box("CapL", (-0.9, 0, 6.6), (0.95, 1.7, 0.5), stone_dark(),
            rot=(0, 0, math.radians(8))),
        box("CapR", (0.95, 0, 6.45), (0.9, 1.7, 0.35), stone_dark(),
            rot=(0, 0, math.radians(-14))),
    ]
    return objs


def brazier():
    objs = []
    for i in range(3):
        a = i * math.tau / 3.0
        leg = cyl(f"Leg{i}", (math.cos(a) * 0.3, math.sin(a) * 0.3, 0.45),
                  0.045, 1.0, iron(), verts=6,
                  rot=(math.sin(a) * 0.42, -math.cos(a) * 0.42, 0))
        objs.append(leg)
    bowl = cone("Bowl", (0, 0, 1.02), 0.52, 0.2, 0.34, iron(), verts=10)
    objs.append(bowl)
    objs.append(cone("Flame", (0, 0, 1.36), 0.24, 0.02, 0.52, flame(), verts=8))
    return objs


def crate():
    objs = [box("Crate", (0, 0, 0.4), (0.4, 0.4, 0.4), wood())]
    for sx in (-0.41, 0.41):
        objs.append(box("Band", (sx, 0, 0.4), (0.03, 0.42, 0.42),
                        mat("WoodDark", (0.2, 0.13, 0.07))))
    return objs


def barrel():
    b = cyl("Barrel", (0, 0, 0.45), 0.34, 0.9, wood(), verts=10)
    for v in b.data.vertices:
        bulge = 1.0 + 0.13 * (1.0 - abs(v.co.z) / 0.45)
        v.co.x *= bulge
        v.co.y *= bulge
    objs = [finish(b, smooth=True)]
    for z in (0.18, 0.72):
        bpy.ops.mesh.primitive_torus_add(major_radius=0.37, minor_radius=0.03,
                                         major_segments=12, minor_segments=5,
                                         location=(0, 0, z))
        objs.append(finish(active(), iron(), smooth=True))
    return objs


def urn():
    u = cyl("Urn", (0, 0, 0.34), 0.26, 0.68, mat("Clay", (0.42, 0.27, 0.17)),
            verts=9)
    for v in u.data.vertices:
        t = (v.co.z + 0.34) / 0.68
        s = 0.55 + 0.75 * math.sin(t * math.pi * 0.85)
        v.co.x *= s
        v.co.y *= s
    return [finish(u, smooth=True),
            cyl("UrnLip", (0, 0, 0.7), 0.17, 0.07, mat("Clay", (0.42, 0.27, 0.17)),
                verts=9)]


def coffin():
    c = box("Coffin", (0, 0, 0.75), (0.34, 0.85, 0.75),
            mat("CoffinWood", (0.23, 0.16, 0.11)))
    for v in c.data.vertices:
        if v.co.y > 0.2:  # shoulder taper toward the head end (+Y depth)
            v.co.x *= 0.72
    return [c, box("Lid", (0, 0.02, 1.52), (0.3, 0.8, 0.05),
                   mat("WoodDark", (0.2, 0.13, 0.07)))]


def tunnel_arch():
    return [
        box("PierL", (-2.0, 0, 1.9), (0.55, 0.7, 1.9), stone()),
        box("PierR", (2.0, 0, 1.9), (0.55, 0.7, 1.9), stone()),
        cyl("ArchRing", (0, 0, 3.8), 2.0, 0.7, stone(),
            rot=(0, 0, 0), verts=12),
        box("InnerDark", (0, -0.1, 1.7), (1.75, 0.55, 1.7), stone_dark()),
        box("Keystone", (0, 0, 5.15), (0.5, 0.75, 0.6), stone_dark()),
    ]


def springboard():
    return [
        cone("BaseRock", (0, 0, 0.3), 0.75, 0.45, 0.6, stone_dark(), verts=7),
        box("Slab", (0, 0.25, 0.78), (0.85, 0.65, 0.13), stone(),
            rot=(math.radians(-17), 0, 0)),
    ]


BUILDERS = [
    (mausoleum, "mausoleum.glb"), (fence, "fence.glb"),
    (gate_pier, "gate_pier.glb"), (dead_tree, "dead_tree.glb"),
    (gravestone_a, "gravestone_a.glb"), (gravestone_b, "gravestone_b.glb"),
    (gravestone_c, "gravestone_c.glb"), (boulder, "boulder.glb"),
    (bridge, "bridge.glb"), (belfry, "belfry.glb"), (brazier, "brazier.glb"),
    (crate, "crate.glb"), (barrel, "barrel.glb"), (urn, "urn.glb"),
    (coffin, "coffin.glb"), (tunnel_arch, "tunnel_arch.glb"),
    (springboard, "springboard.glb"),
]


def main():
    os.makedirs(OUT_DIR, exist_ok=True)
    for fn, name in BUILDERS:
        clear()
        export(fn(), name)
    print("KIT_DONE", len(BUILDERS))


if __name__ == "__main__":
    main()
