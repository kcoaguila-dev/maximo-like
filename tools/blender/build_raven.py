"""Build the Belfry Crow's faceted low-poly raven -> assets/models/raven.glb

Run headless:
  blender --background --python tools/blender/build_raven.py

Modelled in Blender space (front +Y, up +Z), which the glTF exporter
lands in Godot as front -Z / up +Y. Flat-shaded facets throughout —
a tapered body, swept feather-notched wings on shoulder pivots (the
crow script flaps WingL/WingR around their origins), a fan tail and
emissive eyes. Replaces the old purple sphere-egg + board wings.
"""
import math
import os

import bmesh
import bpy

OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..",
                   "assets", "models", "raven.glb")


bpy.ops.wm.read_factory_settings(use_empty=True)


def mat(name, color, roughness=0.9, emission=None, energy=0.0):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    bsdf = m.node_tree.nodes["Principled BSDF"]
    bsdf.inputs["Base Color"].default_value = (*color, 1.0)
    bsdf.inputs["Roughness"].default_value = roughness
    if emission is not None:
        bsdf.inputs["Emission Color"].default_value = (*emission, 1.0)
        bsdf.inputs["Emission Strength"].default_value = energy
    m.use_backface_culling = False
    return m


FEATHER = mat("RavenFeather", (0.045, 0.04, 0.085), 0.92)
BEAK = mat("RavenBeak", (0.09, 0.08, 0.09), 0.6)
EYE = mat("RavenEye", (0.2, 0.02, 0.0), 0.4,
          emission=(1.0, 0.32, 0.1), energy=2.4)


def finish(obj, material):
    obj.data.materials.append(material)
    for p in obj.data.polygons:
        p.use_smooth = False
    bpy.context.view_layer.objects.active = obj
    return obj


def body_rings():
    # (y along body, radius, centre height z) front -> tail.
    rings = [(0.34, 0.125, 0.10), (0.18, 0.205, 0.0), (-0.05, 0.19, -0.01),
             (-0.28, 0.115, 0.03), (-0.44, 0.04, 0.06)]
    verts, faces = [], []
    SEG = 8
    for y, r, cz in rings:
        for j in range(SEG):
            a = 2 * math.pi * j / SEG
            verts.append((r * math.cos(a) * 0.82, y, r * math.sin(a) + cz))
    for i in range(len(rings) - 1):
        for j in range(SEG):
            a = i * SEG + j
            b = i * SEG + (j + 1) % SEG
            c = (i + 1) * SEG + (j + 1) % SEG
            d = (i + 1) * SEG + j
            faces.append((a, b, c, d))
    faces.append(tuple(reversed([j for j in range(SEG)])))          # neck cap
    base = (len(rings) - 1) * SEG
    faces.append(tuple(base + j for j in range(SEG)))                # tail cap
    me = bpy.data.meshes.new("BodyMesh")
    me.from_pydata(verts, [], faces)
    me.update()
    bm = bmesh.new()
    bm.from_mesh(me)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(me)
    bm.free()
    obj = bpy.data.objects.new("BodyPart", me)
    bpy.context.collection.objects.link(obj)
    return finish(obj, FEATHER)


def primitive(kind, name, material, loc, scale=(1, 1, 1), rot=(0, 0, 0),
              **kw):
    bm = bmesh.new()
    if kind == "sphere":
        bmesh.ops.create_uvsphere(bm, u_segments=7, v_segments=5,
                                  radius=1.0, calc_uvs=False)
    elif kind == "cone":
        bmesh.ops.create_cone(bm, segments=8, radius1=kw["r1"],
                              radius2=kw["r2"], depth=kw["depth"],
                              calc_uvs=False)
    elif kind == "cube":
        bmesh.ops.create_cube(bm, size=1.0, calc_uvs=False)
    me = bpy.data.meshes.new(name + "Mesh")
    bm.to_mesh(me)
    bm.free()
    obj = bpy.data.objects.new(name, me)
    obj.location = loc
    obj.scale = scale
    obj.rotation_euler = rot
    bpy.context.collection.objects.link(obj)
    return finish(obj, material)


def wing(name, side):
    # Outline in the XY plane (x = span * side, y = chord, front +Y),
    # extruded thin in Z. Origin = the shoulder flap pivot.
    outline = [(0.02, 0.14), (0.30, 0.10), (0.58, 0.0), (0.78, -0.16),
               (0.60, -0.14), (0.56, -0.23), (0.42, -0.18), (0.38, -0.28),
               (0.24, -0.22), (0.20, -0.30), (0.04, -0.24)]
    t = 0.014
    verts = [(side * x, y, t) for x, y in outline]
    verts += [(side * x, y, -t) for x, y in outline]
    n = len(outline)
    faces = [tuple(range(n)), tuple(reversed(range(n, 2 * n)))]
    for j in range(n):
        k = (j + 1) % n
        faces.append((j, k, n + k, n + j))
    me = bpy.data.meshes.new(name + "Mesh")
    me.from_pydata(verts, [], faces)
    me.update()
    bm = bmesh.new()
    bm.from_mesh(me)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(me)
    bm.free()
    obj = bpy.data.objects.new(name, me)
    obj.location = (side * 0.10, -0.02, 0.10)
    bpy.context.collection.objects.link(obj)
    return finish(obj, FEATHER)


def main():
    parts = [body_rings()]
    parts.append(primitive("sphere", "HeadPart", FEATHER,
                           (0, 0.42, 0.20), scale=(0.14, 0.16, 0.145)))
    parts.append(primitive("cone", "BeakPart", BEAK, (0, 0.56, 0.165),
                           rot=(math.radians(-102), 0, 0),
                           r1=0.055, r2=0.006, depth=0.26))
    tail = primitive("cube", "TailPart", FEATHER, (0, -0.52, 0.075),
                     scale=(0.30, 0.30, 0.026), rot=(math.radians(-10), 0, 0))
    # Fan the tail: widen the far edge (-Y local, away from the body),
    # keep the root narrow.
    for v in tail.data.vertices:
        k = 0.5 - v.co.y  # 0 at root, 1 at tip
        v.co.x *= 0.35 + 0.65 * k
    parts.append(tail)
    for sx in (-1, 1):
        parts.append(primitive("sphere", "EyePart", EYE,
                               (sx * 0.062, 0.50, 0.245), scale=(0.03, 0.03, 0.03)))
    bpy.ops.object.select_all(action="DESELECT")
    for o in parts:
        o.select_set(True)
    bpy.context.view_layer.objects.active = parts[0]
    bpy.ops.object.join()
    torso = bpy.context.view_layer.objects.active
    torso.name = "Torso"
    wl = wing("WingL", -1)
    wr = wing("WingR", 1)
    bpy.ops.object.select_all(action="DESELECT")
    for o in (torso, wl, wr):
        o.select_set(True)
    bpy.ops.export_scene.gltf(filepath=os.path.abspath(OUT),
                              export_format="GLB", use_selection=True)
    print("RAVEN_EXPORTED", OUT)


if __name__ == "__main__":
    main()
