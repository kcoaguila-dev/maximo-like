"""Rebuild stage_01_graveyard.tscn for the v2 Blender-terrain stage.

List-based tscn surgery (duplicate node names exist under different
parents — never key blocks by name alone):
  1. Delete the CSG greybox architecture the terrain/kit replaces.
  2. Re-seat every kept node onto the new terrain heights
     (new_y = old_y - OLDH(x,z) + H(x,z) per zone rules, from
     tools/blender/stage01_height.py).
  3. Swap stage tree instances to the kit dead-tree GLB.
  4. Append the new content: terrain, kit props, starter pocket,
     meadow boulders, springboard, acid-branch stones/cache, catwalk
     bridges, perimeter blockers.
Run: python3 tools/rebuild_stage01.py  (then re-import in Godot)
"""
import math
import os
import re
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(HERE, "blender"))
import stage01_height as S

TSCN = os.path.join(HERE, "..", "src", "world", "stages",
                    "stage_01_graveyard.tscn")

DELETE = set("""PitFloorZ2 Terrace1 Terrace2 Terrace3 StepA StepB BridgeZ3
CatchZ3 GroundZ4W GroundZ4E TrenchZ4 AlcoveZ4 Summit StepC1 StepC2
MeadowFloorWest MeadowFloorEast MeadowFloorNorthStrip MeadowFloorSouthStrip
MeadowTerraceA MeadowTerraceB GroundZ1 SeamFillEast GrassMeadowWest
GrassMeadowEast GrassCourtyardPatch WoodBridgeDeck WoodCatwalkDeck
GrassOverlookMeadow GrassOverlookCourt GrassRampMeadow GrassRampCourt
GrassRampTerrace WallZ1N1 WallZ1N2 WallZ1E WallZ2W WallZ2E1 WallZ2E2
WallZ3E2 WallZ3N WallZ3E1 WallZ4N WallZ4S WallZ4E1 WallZ4E2 WallAlcS
WallAlcW WallAlcE WallZ5E WallZ5W1 WallZ5W2 WallStairN WallStairS
WallZ4Nb AlcoveWallS AlcoveWallE AlcoveWallW1 AlcoveWallW2 MeadowWallS
MeadowWallN WallZ1S CliffZ1W1 CliffZ1W2 CliffZ1W3 CliffZ1W4 CliffMeadowE1
CliffMeadowE2 CliffMeadowE3 CliffMeadowE4 CliffMeadowE5 CliffZ3W1
CliffZ3W2 CliffZ3W3 CliffZ3W4 CliffZ5N1 CliffZ5N2 CliffZ5N3 CliffZ5N4
CliffRidgeN CliffRidgeS CliffRidgeE CliffRidgeW CliffRidgeNW
CliffSpireWBase CliffSpireWMid CliffSpireWCap CliffSpireEBase
CliffSpireEMid CliffSpireECap CliffSpireSBase CliffSpireSMid
CliffSpireSCap CliffSightRidgeE CliffSightRidgeS MausoleumPillarL
MausoleumPillarR MausoleumLintel MausoleumBase MausoleumRoof BridgePierA
BridgePierB AqueductPillarA AqueductPillarB AqueductLintelFallen
BelfryPillarL BelfryPillarR BelfryLintel CatwalkHR CloisterColA1
CloisterColA2 CloisterColB1 CloisterColB2 CloisterBeamA CloisterBeamB
PlinthBase PlinthTop PlinthWell Arch1PillarA Arch1PillarB Arch1Lintel
Arch2PillarA Arch2PillarB Arch2Lintel Arch3PillarA Arch3PillarB
Arch3Lintel Arch4PillarA Arch4PillarB Arch4Lintel""".split())

TREE_SWAP = {"Tree1", "Tree2", "Tree3", "TreeM1", "TreeM2",
             "VistaTree1", "VistaTree2", "VistaTree3", "VistaTree4",
             "VistaTree5", "VistaTree6"}
NO_RESEAT = {"Moon", "MoonHalo", "HazardBasin", "BasinSurface",
             "UndercroftFloor", "UndercroftWallW", "UndercroftWallN",
             "UndercroftWallS"}


def dy_for(name, x, y, z):
    """Return (mode, value): ('dy', delta) or ('set', absolute_y)."""
    if name in NO_RESEAT:
        return ("dy", 0.0)
    if name == "TrapFloor1":
        return ("dy", S.H(x, z))
    if name == "LandingS" or name.startswith("StairU"):
        return ("dy", 0.5)
    if name == "SpitterM":
        return ("set", S.H(24.0, -10.0) + 1.12)
    if name.startswith("VistaFenceZ3E") or name.startswith("VistaFenceZ5S"):
        return ("set", S.H(x, z) + 0.1)
    if name.startswith("VistaFenceZ1S"):
        return ("set", 0.05)
    if name.startswith("VistaFenceMeadow"):
        return ("set", S.H(x, z) + 0.05)
    if name == "PropCourtOverlook":
        return ("set", 0.05)
    if z <= -57.5 and 17 <= x <= 50:
        return ("dy", 2.3)   # catacomb complex (room, vault, nook, return)
    if x >= 41.5 and -55 <= z <= -33:
        return ("dy", 4.0)   # summit
    if 23 <= x <= 42 and -55.5 <= z <= -30.5:
        return ("dy", 0.5)   # Z4 tomb bowl
    if -1 <= x <= 23 and -56 <= z <= -27:
        return ("dy", 0.5)   # Z3 terraces / high road
    if x > 11.5 and -17 <= z <= 8.5:
        return ("dy", S.H(x, z) - S.OLDH(x, z))  # meadow (incl. trap room)
    return ("dy", 0.0)


def fmt(v):
    s = f"{v:.3f}".rstrip("0").rstrip(".")
    return s if s not in ("-0", "") else "0"


def basis_euler(rx, ry, rz, scale=1.0):
    """Godot basis (YXZ euler order) as 9 floats, uniform scale."""
    cx, sx = math.cos(rx), math.sin(rx)
    cy, sy = math.cos(ry), math.sin(ry)
    cz, sz = math.cos(rz), math.sin(rz)
    # R = Ry * Rx * Rz
    m = [
        [cy * cz + sy * sx * sz, -cy * sz + sy * sx * cz, sy * cx],
        [cx * sz, cx * cz, -sx],
        [-sy * cz + cy * sx * sz, sy * sz + cy * sx * cz, cy * cx],
    ]
    return [m[r][c] * scale for r in range(3) for c in range(3)]


def transform_str(basis, pos):
    nums = [fmt(v) for v in basis] + [fmt(v) for v in pos]
    return "Transform3D(" + ", ".join(nums) + ")"


IDENT = [1, 0, 0, 0, 1, 0, 0, 0, 1]


def inst_block(name, ext_id, pos, euler=(0, 0, 0), scale=1.0, extra=""):
    b = basis_euler(*[math.radians(a) for a in euler], scale=scale)
    out = f'[node name="{name}" parent="." instance=ExtResource("{ext_id}")]\n'
    out += f"transform = {transform_str(b, pos)}\n"
    if extra:
        out += extra
    return out


def main():
    text = open(TSCN).read()
    head, rest = text.split("[node ", 1)
    blocks = ["[node " + b for b in rest.split("\n[node ")]

    def block_name(b):
        m = re.match(r'\[node name="([^"]+)"', b)
        return m.group(1) if m else ""

    def block_parent(b):
        m = re.search(r'parent="([^"]*)"', b)
        return m.group(1) if m else None

    kept = []
    deleted = 0
    for b in blocks:
        name = block_name(b)
        if block_parent(b) == "." and name in DELETE:
            deleted += 1
            continue
        kept.append(b)
    print(f"deleted {deleted} CSG blocks")

    # Re-seat + tree swap on kept root-level blocks.
    reseated = 0
    out_blocks = []
    for b in kept:
        name = block_name(b)
        if block_parent(b) == ".":
            if name in TREE_SWAP:
                b = re.sub(r'instance=ExtResource\("[^"]+"\)',
                           'instance=ExtResource("k_tree")', b, count=1)
            tm = re.search(
                r'transform = Transform3D\(([^)]*)\)', b)
            if tm:
                vals = [float(v) for v in tm.group(1).split(",")]
                x, y, z = vals[9], vals[10], vals[11]
                mode, val = dy_for(name, x, y, z)
                ny = val if mode == "set" else y + val
                if abs(ny - y) > 0.001:
                    reseated += 1
                vals[10] = ny
                new_t = "Transform3D(" + ", ".join(fmt(v) for v in vals) + ")"
                b = b[:tm.start()] + f"transform = {new_t}" + b[tm.end():]
        out_blocks.append(b)
    print(f"reseated {reseated} nodes")

    # New ext_resources into the header.
    new_exts = [
        ("k_terrain", "PackedScene", "res://src/world/stages/stage01_terrain.tscn"),
        ("k_mausoleum", "PackedScene", "res://assets/models/props/mausoleum.glb"),
        ("k_belfry", "PackedScene", "res://assets/models/props/belfry.glb"),
        ("k_bridge", "PackedScene", "res://assets/models/props/bridge.glb"),
        ("k_arch", "PackedScene", "res://assets/models/props/tunnel_arch.glb"),
        ("k_boulder", "PackedScene", "res://assets/models/props/boulder.glb"),
        ("k_spring", "PackedScene", "res://assets/models/props/springboard.glb"),
        ("k_fence", "PackedScene", "res://assets/models/props/fence.glb"),
        ("k_tree", "PackedScene", "res://assets/models/props/dead_tree.glb"),
        ("k_gsa", "PackedScene", "res://assets/models/props/gravestone_a.glb"),
        ("k_brazier", "PackedScene", "res://assets/models/props/brazier.glb"),
    ]
    ext_lines = "".join(
        f'[ext_resource type="{t}" path="{p}" id="{i}"]\n'
        for i, t, p in new_exts)
    last_ext = list(re.finditer(r"\[ext_resource [^\]]*\]\n", head))[-1]
    head = head[:last_ext.end()] + ext_lines + head[last_ext.end():]

    # ---- appended content ----
    add = []
    add.append(inst_block("Stage01Terrain", "k_terrain", (0, 0, 0)))
    add.append(inst_block("Mausoleum1", "k_mausoleum", (-13.5, 0, -3.2),
                          euler=(0, 180, 0), scale=0.9))
    add.append(inst_block("Belfry1", "k_belfry", (63.4, 10.0, -44),
                          euler=(0, 90, 0), scale=1.35))
    add.append(inst_block("BridgeSummit", "k_bridge", (43.5, 7.48, -44),
                          euler=(0, 90, -12)))
    add.append(inst_block("MausoleumRuin", "k_bridge", (24, S.H(24, -10) - 0.15, -10)))
    add.append(inst_block("CatwalkBridge1", "k_bridge", (4.6, 4.68, -44.6),
                          euler=(0, 90, 0)))
    add.append(inst_block("CatwalkBridge2", "k_bridge", (4.6, 4.68, -50.6),
                          euler=(0, 90, 0)))
    add.append(inst_block("ArchCourtyard", "k_arch", (7, 0, -7.5),
                          euler=(0, 180, 0)))
    add.append(inst_block("ArchCauseway", "k_arch", (8, 1.1, -27.6),
                          euler=(0, 180, 0)))
    add.append(inst_block("ArchZ4Gate", "k_arch", (22.5, 5.0, -50),
                          euler=(0, 90, 0)))
    add.append(inst_block("ArchMouth", "k_arch", (29.7, 6.0, -58.0),
                          euler=(0, 180, 0), scale=1.1))
    # Starter pocket (Zone 1 west): tree, buried chest, gravestone, fence.
    add.append(inst_block("PocketTree", "k_tree", (-20, 0, 4.5),
                          euler=(0, 40, 0)))
    add.append(inst_block("PocketStone", "k_gsa", (-21, 0, 6.2),
                          euler=(8, 20, 0)))
    add.append(inst_block("PocketFence", "k_fence", (-19.5, 0, 8.3)))
    # ChestPocket uses the buried_chest ext id found in the scene ("bc").
    add.append(inst_block("ChestPocket", "bc", (-19.5, 0, 1.8)))
    # Meadow boulders + springboard + acid branch.
    for nm, x, z, sc in (("BoulderM1", 22, 2, 1.15), ("BoulderM2", 25, -14, 1.3),
                         ("BoulderM3", 40, 3, 1.05)):
        add.append(inst_block(nm, "k_boulder", (x, S.H(x, z) - 0.15, z),
                              euler=(0, x * 7 % 60, 0), scale=sc))
    add.append(inst_block("Springboard1", "k_spring", (11.0, 0.1, -16.8),
                          euler=(0, -30, 0)))
    for i, (x, z) in enumerate(((16.5, -21.5), (19, -23), (21.5, -24.5))):
        add.append(inst_block(f"BranchStone{i + 1}", "k_boulder",
                              (x, S.H(x, z) + 0.05, z), scale=0.45))
    add.append(inst_block("BranchCache", "bp", (23.5, S.H(23.5, -25.5), -25.5),
                          extra="variant = 2\n"))
    # Kit braziers (visual flame; gameplay OilBraziers are separate).
    for nm, x, y, z in (("KitBrazier1", -15.5, 0, 0.8), ("KitBrazier2", -11.5, 0, 0.8),
                        ("KitBrazier3", 28.6, 6.0, -57.6), ("KitBrazier4", 42.2, 8.3, -41)):
        add.append(inst_block(nm, "k_brazier", (x, y, z)))

    # Amber point lights at the kit braziers (brief: warm pools at the
    # courtyard, alcove cave, catacomb entrance, and bridge arches).
    for i, (x, y, z) in enumerate(((-15.5, 1.6, 0.8), (-11.5, 1.6, 0.8),
                                   (28.6, 7.6, -57.6), (42.2, 9.9, -41))):
        add.append(f'[node name="KitLight{i + 1}" type="OmniLight3D" parent="."]\n'
                   f"transform = {transform_str(IDENT, (x, y, z))}\n"
                   'light_color = Color(1, 0.62, 0.25, 1)\n'
                   'light_energy = 1.4\n'
                   'omni_range = 7.0\n\n')

    # Collision bodies for boulders / springboard / catwalk (sub-resources
    # are added to the header below).
    def body_block(name, pos, shape_id, scale=1.0, euler=(0, 0, 0)):
        b = basis_euler(*[math.radians(a) for a in euler], scale=scale)
        out = f'[node name="{name}" type="StaticBody3D" parent="."]\n'
        out += f"transform = {transform_str(b, pos)}\n\n"
        out += f'[node name="Collision" type="CollisionShape3D" parent="{name}"]\n'
        out += f'shape = SubResource("{shape_id}")\n'
        return out

    add.append(body_block("BoulderM1Body", (22, S.H(22, 2) + 0.4, 2), "v2sph", scale=1.15))
    add.append(body_block("BoulderM2Body", (25, S.H(25, -14) + 0.45, -14), "v2sph", scale=1.3))
    add.append(body_block("BoulderM3Body", (40, S.H(40, 3) + 0.35, 3), "v2sph", scale=1.05))
    add.append(body_block("SpringboardBody", (11.0, 0.45, -16.8), "v2sbx",
                          euler=(0, -30, 0)))
    add.append(body_block("CatwalkBody", (4.6, 5.7, -47), "v2cat"))

    # Perimeter blocker ring (invisible, group perimeter_wall).
    ring = [((-24.5, 4, 4), (1.5, 9, 12)), ((28, 4, 8.2), (62, 9, 1.5)),
            ((33, 5, -17.5), (26, 9, 1.5)),
            ((47.5, 5, -4), (1.5, 9, 24)), ((64.5, 14, -44), (1.5, 9, 20)),
            ((53, 14, -54.5), (20, 9, 1.5)), ((53, 14, -33.5), (20, 9, 1.5)),
            ((30, 10, -96), (16, 9, 1.5)), ((-5.5, 4, -33), (1.5, 9, 12))]
    pb = ['[node name="PerimeterBlockers" type="StaticBody3D" parent="." groups=["perimeter_wall"]]\n']
    for i, (pos, _size) in enumerate(ring):
        pb.append(f'[node name="Block{i + 1}" type="CollisionShape3D" parent="PerimeterBlockers"]\n')
        pb.append(f"transform = {transform_str(IDENT, pos)}\n")
        pb.append(f'shape = SubResource("v2pb{i + 1}")\n\n')
    add.append("".join(pb))

    # New sub-resources into the header.
    subs = ['[sub_resource type="SphereShape3D" id="v2sph"]\nradius = 0.95\n\n',
            '[sub_resource type="BoxShape3D" id="v2sbx"]\nsize = Vector3(1.5, 0.5, 1.3)\n\n',
            '[sub_resource type="BoxShape3D" id="v2cat"]\nsize = Vector3(1.8, 0.5, 10)\n\n']
    for i, (_pos, size) in enumerate(ring):
        subs.append(f'[sub_resource type="BoxShape3D" id="v2pb{i + 1}"]\n'
                    f'size = Vector3({fmt(size[0])}, {fmt(size[1])}, {fmt(size[2])})\n\n')
    head = head + "".join(subs)

    parts = []
    for b in out_blocks:
        parts.append(b if b.startswith("[node ") else "[node " + b)
    for b in add:
        parts.append(b if b.startswith("[node ") else "[node " + b)
    body_text = "\n".join(p.rstrip("\n") + "\n" for p in parts)
    full = head + body_text
    # V2 light lift: brighter moon + ambient so the darker vertex-color
    # terrain reads at the tuned camera distance (values unique in file).
    assert full.count("ambient_light_energy = 0.35") == 1
    full = full.replace("ambient_light_energy = 0.35",
                        "ambient_light_energy = 0.5")
    assert full.count("light_energy = 1.05") == 1  # the Sun only
    full = full.replace("light_energy = 1.05", "light_energy = 1.25")
    # Recompute load_steps: ext + sub resources + 1.
    n_ext = len(re.findall(r"\[ext_resource ", full))
    n_sub = len(re.findall(r"\[sub_resource ", full))
    full = re.sub(r"load_steps=\d+", f"load_steps={n_ext + n_sub + 1}",
                  full, count=1)
    open(TSCN, "w").write(full)
    print(f"nodes now: {full.count('[node ')}, "
          f"ext={n_ext} sub={n_sub} load_steps={n_ext + n_sub + 1}")


if __name__ == "__main__":
    main()
