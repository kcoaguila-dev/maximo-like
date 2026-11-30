"""Build the Stage 1 v2 terrain -> assets/models/stage01_v2_terrain.glb

Run headless:
  blender --background --python tools/blender/build_stage01_v2_terrain.py

One continuous smooth-shaded low-poly heightfield (1.75 m grid) sampled
from stage01_v2_height.H() — an organic S-curve valley of blended
bowls/plateaus, not the old rectangular grid. Vertex colors carry the
shader blend weights (R grass, G dirt, B cobble, A bog tint); the rock
blend is slope-driven in the shader. No holes: the catacombs are a
roofed interior built ON the mesa, and the trap room is a floor slab
inside that interior, so the terrain stays one sealed sheet.
Blender-space mapping: vertex (gx, -gz, H) so the glTF export lands in
Godot as (gx, H, gz). Face order (a, a+nx, a+nx+1, a+1) faces UP in
Godot (the naive order faces down and physics ignores it).
"""
import os
import sys

import bpy

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import stage01_v2_height as S

OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..",
                   "assets", "models", "stage01_v2_terrain.glb")
STEP = 1.75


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
            colors.append(S.blend_weights(gx, gz, h))
    faces = []
    for j in range(nz - 1):
        for i in range(nx - 1):
            a = j * nx + i
            faces.append((a, a + nx, a + nx + 1, a + 1))
    mesh = bpy.data.meshes.new("Stage01V2Terrain")
    mesh.from_pydata(verts, [], faces)
    mesh.update()
    color_layer = mesh.color_attributes.new(name="Color",
                                            type="FLOAT_COLOR",
                                            domain="POINT")
    for idx, c in enumerate(colors):
        color_layer.data[idx].color = (c[0], c[1], c[2], c[3])
    mat = bpy.data.materials.new("TerrainBlendWeights")
    mat.use_nodes = True
    vcol = mat.node_tree.nodes.new("ShaderNodeVertexColor")
    bsdf = mat.node_tree.nodes["Principled BSDF"]
    mat.node_tree.links.new(vcol.outputs["Color"], bsdf.inputs["Base Color"])
    bsdf.inputs["Roughness"].default_value = 1.0
    mesh.materials.append(mat)
    obj = bpy.data.objects.new("Stage01V2Terrain", mesh)
    bpy.context.scene.collection.objects.link(obj)
    for poly in mesh.polygons:
        poly.use_smooth = True
    mesh.calc_loop_triangles()
    print(f"V2TERRAIN verts={len(verts)} tris={len(mesh.loop_triangles)}")
    os.makedirs(os.path.dirname(OUT), exist_ok=True)
    bpy.ops.export_scene.gltf(filepath=os.path.abspath(OUT),
                              export_format="GLB", export_apply=True)
    print("V2TERRAIN_EXPORTED", os.path.abspath(OUT))


if __name__ == "__main__":
    main()
