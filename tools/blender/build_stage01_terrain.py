"""Build the Stage 1 valley terrain -> assets/models/stage01_terrain.glb

Run headless:
  blender --background --python tools/blender/build_stage01_terrain.py

One continuous smooth-shaded low-poly heightfield (2 m grid) sampled
from stage01_height.H(), with vertex colors (grass / dirt path /
courtyard+summit cobble / slate cliff / bog moss) and two real holes
(trap room, undercroft) where interior room geometry takes over.
Blender-space mapping: vertex (gx, -gz, H) so the glTF export lands in
Godot as (gx, H, gz). Modern storybook style: smooth shading, soft
vertex-color gradients, no textures.
"""
import os
import sys

import bpy
from mathutils import Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import stage01_height as S

OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..",
                   "assets", "models", "stage01_terrain.glb")
STEP = 2.0


def in_hole(x, z):
    for hx0, hx1, hz0, hz1 in (S.TRAP_HOLE, S.UNDERCROFT_HOLE):
        if hx0 <= x <= hx1 and hz0 <= z <= hz1:
            return True
    return False


def main():
    bpy.ops.wm.read_homefile(use_empty=True)
    x0, x1, z0, z1 = S.GRID
    nx = int((x1 - x0) / STEP) + 1
    nz = int((z1 - z0) / STEP) + 1
    verts = []
    colors = []
    for j in range(nz):
        gz = z0 + j * STEP
        for i in range(nx):
            gx = x0 + i * STEP
            h = S.H(gx, gz)
            verts.append((gx, -gz, h))
            # Slope estimate for the cliff color.
            e = 1.0
            slope = max(abs(S.H(gx + e, gz) - S.H(gx - e, gz)),
                        abs(S.H(gx, gz + e) - S.H(gx, gz - e))) / (2 * e)
            colors.append(S.vertex_color(gx, gz, h, slope))
    faces = []
    for j in range(nz - 1):
        for i in range(nx - 1):
            cx = x0 + (i + 0.5) * STEP
            cz = z0 + (j + 0.5) * STEP
            if in_hole(cx, cz):
                continue
            a = j * nx + i
            # Winding must face UP in Godot space: because Blender Y is
            # -gz, the naive (a, a+1, ...) order points normals DOWN
            # (Godot physics ignores downward trimesh faces — the
            # player fell through). This order faces up.
            faces.append((a, a + nx, a + nx + 1, a + 1))
    mesh = bpy.data.meshes.new("Stage01Terrain")
    mesh.from_pydata(verts, [], faces)
    mesh.update()
    color_layer = mesh.color_attributes.new(name="Color", type="FLOAT_COLOR",
                                            domain="POINT")
    for idx, c in enumerate(colors):
        color_layer.data[idx].color = (c[0], c[1], c[2], 1.0)
    mat = bpy.data.materials.new("TerrainVertexColor")
    mat.use_nodes = True
    bsdf = mat.node_tree.nodes["Principled BSDF"]
    bsdf.inputs["Roughness"].default_value = 1.0
    vcol = mat.node_tree.nodes.new("ShaderNodeVertexColor")
    mat.node_tree.links.new(vcol.outputs["Color"], bsdf.inputs["Base Color"])
    mesh.materials.append(mat)
    obj = bpy.data.objects.new("Stage01Terrain", mesh)
    bpy.context.scene.collection.objects.link(obj)
    for poly in mesh.polygons:
        poly.use_smooth = True
    print(f"TERRAIN verts={len(verts)} tris={triangles_count(mesh)}")
    os.makedirs(os.path.dirname(OUT), exist_ok=True)
    bpy.ops.export_scene.gltf(filepath=os.path.abspath(OUT),
                              export_format="GLB", export_apply=True)
    print("TERRAIN_EXPORTED", os.path.abspath(OUT))


def triangles_count(mesh):
    mesh.calc_loop_triangles()
    return len(mesh.loop_triangles)


if __name__ == "__main__":
    main()
