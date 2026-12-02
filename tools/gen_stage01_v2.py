#!/usr/bin/env python3
"""Generate the clean-slate Stage 1 v2 scene (stage_01_graveyard.tscn).

100% fresh layout on the v2 map's organic S-curve — no coordinates or
blocks are read from the legacy scene. Terrain seating comes from
tools/blender/stage01_v2_height.py (the same field the terrain GLB was
built from). All dressing is real KayKit pack GLBs (assets/packs/);
gameplay objects are the existing prefabs. Run:

    python3 tools/gen_stage01_v2.py
"""
import math
import os
import random
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, os.path.join(ROOT, "tools", "blender"))
import stage01_v2_height as HF

OUT = os.path.join(ROOT, "src", "world", "stages", "stage_01_graveyard.tscn")

EXT = {}    # id -> (type, path)
SUBS = {}   # id -> body text
NODES = []  # emitted node blocks
_counter = {}


def ext(eid, etype, path):
    EXT[eid] = (etype, path)
    return eid


def _num(v):
    s = f"{v:.3f}".rstrip("0").rstrip(".")
    return s if s not in ("-0", "") else "0"


def _basis(yaw=0.0, pitch=0.0, roll=0.0, scale=(1.0, 1.0, 1.0)):
    """Godot basis columns for R = Ry(yaw) @ Rx(pitch) @ Rz(roll), scaled."""
    cy, sy = math.cos(yaw), math.sin(yaw)
    cp, sp = math.cos(pitch), math.sin(pitch)
    cr, sr = math.cos(roll), math.sin(roll)
    # Ry @ Rx @ Rz, worked out column by column.
    m = [
        [cy * cr + sy * sp * sr, -cy * sr + sy * sp * cr, sy * cp],
        [cp * sr, cp * cr, -sp],
        [-sy * cr + cy * sp * sr, sy * sr + cy * sp * cr, cy * cp],
    ]
    cols = []
    for c in range(3):
        cols.append((m[0][c] * scale[c], m[1][c] * scale[c], m[2][c] * scale[c]))
    return cols  # [x_axis, y_axis, z_axis]


def xform(x, y, z, yaw=0.0, pitch=0.0, roll=0.0, scale=(1.0, 1.0, 1.0)):
    c = _basis(yaw, pitch, roll, scale)
    # The .tscn Transform3D literal is stored ROW-major: the loader
    # reads basis.x = (t0, t3, t6), basis.y = (t1, t4, t7),
    # basis.z = (t2, t5, t8). Emitting the columns directly (as the
    # GDScript constructor takes them) transposes every rotation —
    # the bridge rails rendered at the INVERSE yaw and cut across
    # the lane (found 2026-11-30 via engine probe, not file parsing).
    vals = [c[0][0], c[1][0], c[2][0], c[0][1], c[1][1], c[2][1],
            c[0][2], c[1][2], c[2][2], x, y, z]
    return "Transform3D(" + ", ".join(_num(v) for v in vals) + ")"


def node(header, lines=()):
    block = [header]
    block.extend(lines)
    NODES.append("\n".join(block))


# Solid-prop collision footprints (local units, pre-scale): props in
# this table get an invisible StaticBody box so the player (and
# enemies) can no longer walk through trees, graves, rocks, fences,
# lanterns and shrines. Small ground dressing (tufts, bones, skulls,
# pebbles at scatter scale) stays walk-over by design.
COLLIDE = {
    "hw_tree_dead_medium": (0.55, 3.2, 0.55),
    "hw_tree_dead_large": (0.7, 4.2, 0.7),
    "hw_tree_dead_large_decorated": (0.7, 5.0, 0.7),
    "hw_gravestone": (0.95, 1.15, 0.3),
    "hw_grave_A": (0.95, 1.15, 0.3),
    "hw_grave_B": (0.95, 1.15, 0.3),
    "hw_gravemarker_A": (0.8, 0.9, 0.25),
    "hw_gravemarker_B": (0.8, 0.9, 0.25),
    "hw_lantern_standing": (0.3, 1.05, 0.3),
    "hw_fence": (1.85, 1.1, 0.18),
    "hw_fence_broken": (1.85, 1.1, 0.18),
    "hw_fence_pillar": (0.45, 1.35, 0.45),
    "hw_pumpkin_orange_jackolantern": (0.55, 0.5, 0.55),
    "hw_pumpkin_orange_small": (0.55, 0.5, 0.55),
    "hw_bench": (1.6, 0.85, 0.55),
    "hw_crypt": (4.4, 3.4, 4.8),
    "dg_pillar": (0.85, 3.2, 0.85),
    # 2026-12-01 pass-through audit (Kazuo stood inside a hall
    # coffin on the live build): solid dressing that was missing.
    "hw_coffin": (2.1, 0.95, 1.05),
    "hw_ribcage": (1.6, 0.8, 1.1),
    "dg_candle_triple": (0.4, 0.6, 0.4),
    "dg_chest_gold": (1.1, 0.75, 0.75),
    "dg_rubble_half": (1.3, 0.65, 1.3),
    "dg_rubble_large": (2.1, 1.7, 2.1),
    "sh": (1.05, 2.3, 1.05),
}


def inst(name, parent, eid, x=0.0, y=0.0, z=0.0, yaw=0.0, pitch=0.0,
         roll=0.0, scale=(1.0, 1.0, 1.0), props=()):
    lines = []
    if (x, y, z) != (0.0, 0.0, 0.0) or yaw or pitch or roll or scale != (1.0, 1.0, 1.0):
        lines.append("transform = " + xform(x, y, z, yaw, pitch, roll, scale))
    lines.extend(props)
    node(f'[node name="{name}" parent="{parent}" instance=ExtResource("{eid}")]', lines)
    if eid == "hw_arch_gate":
        # Two pillar boxes; the arch opening stays walkable.
        for sgn in (-1.0, 1.0):
            ox = math.cos(yaw) * 1.35 * sgn
            oz = -math.sin(yaw) * 1.35 * sgn
            body_box(uniq("Blk"), parent, x + ox, y + 1.5, z + oz,
                     0.6, 3.0, 0.6, yaw)
    elif eid in COLLIDE:
        w, h, d = COLLIDE[eid]
        body_box(uniq("Blk"), parent, x, y + h * scale[1] / 2.0 - 0.05, z,
                 w * scale[0], h * scale[1], d * scale[2], yaw)


def coin(parent, x, y, z, value=1):
    # A placed LootOrb in pickup mode: bobs in place, vacuums to
    # the player up close and credits real gold (coin trails).
    plain(uniq("Coin"), parent, "MeshInstance3D", x, y, z,
          props=['script = ExtResource("lo")', 'placed = true',
                 'coin_value = %d' % value])


def plain(name, parent, ntype, x=0.0, y=0.0, z=0.0, yaw=0.0, props=()):
    lines = []
    if (x, y, z) != (0.0, 0.0, 0.0) or yaw:
        lines.append("transform = " + xform(x, y, z, yaw))
    lines.extend(props)
    node(f'[node name="{name}" type="{ntype}" parent="{parent}"]', lines)


def box_shape_id(sx, sy, sz):
    raw = f"{_num(sx)}_{_num(sy)}_{_num(sz)}"
    key = "shape_" + raw.replace(".", "p").replace("-", "m")
    if key not in SUBS:
        SUBS[key] = f'[sub_resource type="BoxShape3D" id="{key}"]\nsize = Vector3({_num(sx)}, {_num(sy)}, {_num(sz)})'
    return key


def body_box(name, parent, cx, cy, cz, sx, sy, sz, yaw=0.0):
    """Invisible StaticBody3D blocker with a deduped box shape."""
    sid = box_shape_id(sx, sy, sz)
    node(f'[node name="{name}" type="StaticBody3D" parent="{parent}"]',
         ["transform = " + xform(cx, cy, cz, yaw)])
    node(f'[node name="Collision" type="CollisionShape3D" parent="{parent}/{name}"]',
         [f'shape = SubResource("{sid}")'])


def ramp(name, parent, cx, cy, cz, sx, sy, sz, yaw=0.0, pitch=0.0, roll=0.0):
    """Visible stone ramp (CSG box, collision on, PS2 stone applied
    at runtime by stage_01). The ONLY walkable way up a rise in
    this game: a CharacterBody has no step-up and mantle is
    airborne-only, so thresholds and pit exits are ramps, never
    steps (probe-verified 2026-12-01: a 0.15 m face stops the
    knight dead, and 0.53 m 'steps' were equally unwalkable)."""
    node(f'[node name="{name}" type="CSGBox3D" parent="{parent}"]',
         ["transform = " + xform(cx, cy, cz, yaw, pitch, roll),
          f"size = Vector3({_num(sx)}, {_num(sy)}, {_num(sz)})",
          "use_collision = true"])


def csg_box(name, parent, cx, cy, cz, sx, sy, sz, yaw=0.0, collide=False):
    """Visible PS2-material box (stage_01 routes the material by name
    prefix at runtime: Cliff* = crag rock, default = cobble path).
    collide=True gives the box real collision (parapets, posts);
    slabs/piers stay visual and keep their tuned collision bodies."""
    node(f'[node name="{name}" type="CSGBox3D" parent="{parent}"]',
         ["transform = " + xform(cx, cy, cz, yaw),
          f"size = Vector3({_num(sx)}, {_num(sy)}, {_num(sz)})",
          f"use_collision = {'true' if collide else 'false'}"])


def uniq(prefix):
    _counter[prefix] = _counter.get(prefix, 0) + 1
    return f"{prefix}{_counter[prefix]}"


def H(x, z):
    return HF.H_mesh(x, z)  # seat on the rendered mesh surface, not analytic H


def seat(name, parent, eid, x, z, yaw=0.0, sink=0.15, scale=(1.0, 1.0, 1.0), props=()):
    inst(name, parent, eid, x, H(x, z) - sink, z, yaw=yaw, scale=scale, props=props)


_RNG = random.Random(7)


def scatter(parent, cx, cz, radius, tufts=0, pebbles=0, bones=0, skulls=0):
    """Deterministic ground dressing: grass tufts, pebble clusters,
    fallen bones and the odd skull, seated on the terrain mesh."""
    def ring():
        a = _RNG.uniform(0, 6.283)
        r = radius * (0.3 + 0.7 * _RNG.random())
        return cx + math.cos(a) * r, cz + math.sin(a) * r
    for _ in range(tufts):
        x, z = ring()
        s = _RNG.uniform(0.8, 1.5)
        seat(uniq("Tuft"), parent, "tuft", x, z, yaw=_RNG.uniform(0, 3.14),
             sink=0.03, scale=(s, s * _RNG.uniform(0.8, 1.25), s))
    for _ in range(pebbles):
        x, z = ring()
        s = _RNG.uniform(0.10, 0.22)
        seat(uniq("Pebble"), parent, "dg_rubble_half", x, z,
             yaw=_RNG.uniform(0, 3.14), sink=0.10, scale=(s, s * 0.7, s))
    for i in range(bones):
        x, z = ring()
        seat(uniq("Bones"), parent, "hw_bone_" + "ABC"[i % 3], x, z,
             yaw=_RNG.uniform(0, 3.14), sink=0.06)
    for _ in range(skulls):
        x, z = ring()
        seat(uniq("SkullProp"), parent, "hw_skull", x, z,
             yaw=_RNG.uniform(0, 3.14), sink=0.05)


# ---------------------------------------------------------------- resources
def register_resources():
    P = "res://src/world/prefabs/"
    E = "res://src/entities/"
    ext("ss", "Script", "res://src/world/stages/stage_01.gd")
    ext("am", "Script", "res://src/audio/audio_manager.gd")
    ext("cv", "Script", "res://src/vfx/combat_vfx.gd")
    ext("lo", "Script", "res://src/vfx/loot_orb.gd")
    ext("mo", "Script", "res://src/ui/menu_overlay.gd")
    ext("mset", "Script", "res://src/ui/settings_panel.gd")
    ext("am2", "Script", "res://src/vfx/ambient_motes.gd")
    ext("lk", "Script", P + "ambush_lockdown.gd")
    ext("hb", "Script", P + "hazard_basin.gd")
    ext("p", "PackedScene", E + "player/player.tscn")
    ext("h", "PackedScene", "res://src/ui/hud.tscn")
    ext("s", "PackedScene", E + "enemies/crypt_skeleton.tscn")
    ext("g", "PackedScene", E + "enemies/shielded_boneguard.tscn")
    ext("cc", "PackedScene", E + "enemies/crypt_captain.tscn")
    ext("sp", "PackedScene", E + "enemies/grave_spitter.tscn")
    ext("wd", "PackedScene", E + "enemies/bell_tower_warden.tscn")
    ext("sh", "PackedScene", P + "checkpoint_shrine.tscn")
    ext("ac", "PackedScene", P + "acid_pool.tscn")
    ext("bs", "PackedScene", P + "bell_switch.tscn")
    ext("sg", "PackedScene", P + "sealed_gate.tscn")
    ext("swp", "PackedScene", P + "soul_weapon_pedestal.tscn")
    ext("bc", "PackedScene", P + "buried_chest.tscn")
    ext("mp", "PackedScene", P + "moving_platform.tscn")
    ext("ep", "PackedScene", P + "exit_portal.tscn")
    ext("ag", "PackedScene", P + "ambush_grave.tscn")
    ext("sw", "PackedScene", P + "secret_wall.tscn")
    ext("tp", "PackedScene", P + "trap_floor.tscn")
    ext("rb", "PackedScene", P + "rolling_bell.tscn")
    ext("bp", "PackedScene", P + "breakable_prop.tscn")
    ext("bf", "PackedScene", P + "brazier_fire.tscn")
    ext("tv2", "PackedScene", "res://src/world/stages/stage01_v2_terrain.tscn")
    HW = "res://assets/packs/halloween/gltf/"
    for name in ("crypt", "arch_gate", "fence", "fence_broken", "fence_gate",
                 "fence_pillar", "tree_dead_large", "tree_dead_large_decorated",
                 "tree_dead_medium",
                 "tree_dead_small", "tree_pine_yellow_medium",
                 "tree_pine_orange_small", "gravestone", "grave_A", "grave_B",
                 "gravemarker_A", "gravemarker_B", "coffin", "lantern_standing",
                 "pumpkin_orange_jackolantern", "pumpkin_orange_small",
                 "skull", "ribcage", "bench", "pillar",
                 "bone_A", "bone_B", "bone_C"):
        ext("hw_" + name, "PackedScene", HW + name + ".gltf")
    DG = "res://assets/packs/dungeon/"
    for name in ("wall", "wall_arched", "wall_doorway_sides", "wall_broken",
                 "wall_cracked", "wall_half", "pillar", "torch_lit",
                 "torch_mounted", "floor_tile_large", "floor_tile_small",
                 "floor_tile_small_weeds_A", "floor_tile_small_broken_A",
                 "rubble_large", "rubble_half",
                 "banner_patternA_red", "barrier", "candle_triple"):
        ext("dg_" + name, "PackedScene", DG + name + ".gltf.glb")
    # A few dungeon models ship as plain .glb (no .gltf infix).
    ext("dg_wall_doorway", "PackedScene", DG + "wall_doorway.glb")
    ext("dg_chest_gold", "PackedScene", DG + "chest_gold.glb")
    ext("tuft", "PackedScene", "res://assets/models/grass_tuft.glb")


# ---------------------------------------------------------------- infra
def infra_subs():
    SUBS["ls"] = ('[sub_resource type="LabelSettings" id="ls"]\n'
                  "font_size = 42")
    SUBS["skymat"] = ('[sub_resource type="ProceduralSkyMaterial" id="skymat"]\n'
                      "sky_top_color = Color(0.05, 0.035, 0.14, 1)\n"
                      "sky_horizon_color = Color(0.30, 0.20, 0.48, 1)\n"
                      "sky_curve = 0.16\n"
                      "ground_bottom_color = Color(0.02, 0.015, 0.05, 1)\n"
                      "ground_horizon_color = Color(0.20, 0.13, 0.34, 1)")
    SUBS["sky"] = ('[sub_resource type="Sky" id="sky"]\n'
                   'sky_material = SubResource("skymat")')
    SUBS["moonmat"] = ('[sub_resource type="StandardMaterial3D" id="moonmat"]\n'
                       "shading_mode = 0\n"
                       "albedo_color = Color(0.93, 0.96, 1, 1)\n"
                       "disable_fog = true")
    SUBS["moonmesh"] = ('[sub_resource type="SphereMesh" id="moonmesh"]\n'
                        "radius = 7.0\nheight = 14.0\nradial_segments = 32\nrings = 16")
    # Catacombs ceiling visual: the roof tiles are single-sided
    # (invisible from below - the sky showed through the "roof"),
    # so a solid dark slab hangs just under them inside zone 5.
    SUBS["ceilmesh"] = ('[sub_resource type="BoxMesh" id="ceilmesh"]\n'
                        "size = Vector3(38, 0.3, 36)")
    SUBS["ceilmat"] = ('[sub_resource type="StandardMaterial3D" id="ceilmat"]\n'
                       "albedo_color = Color(0.13, 0.12, 0.17, 1)\n"
                       "roughness = 1.0")
    # Soft halo: a billboarded radial-gradient sprite (a hard-edged
    # halo SPHERE read as a grey sticker ring in playtest shots).
    ext("glowtex", "Texture2D", "res://assets/textures/moon_glow.png")
    ext("titlelogo", "Texture2D", "res://assets/ui/title_logo.png")
    SUBS["gscrim"] = ('[sub_resource type="Gradient" id="gscrim"]\n'
                      "offsets = PackedFloat32Array(0, 1)\n"
                      "colors = PackedColorArray(0, 0, 0, 0.34, 0, 0, 0, 0)")
    SUBS["tscrim"] = ('[sub_resource type="GradientTexture2D" id="tscrim"]\n'
                      'gradient = SubResource("gscrim")\n'
                      "width = 512\nheight = 512\nfill = 1\n"
                      "fill_from = Vector2(0.5, 0.44)\nfill_to = Vector2(0.99, 0.44)")
    SUBS["halomat"] = ('[sub_resource type="StandardMaterial3D" id="halomat"]\n'
                       "shading_mode = 0\ntransparency = 1\n"
                       "albedo_texture = ExtResource(\"glowtex\")\n"
                       "billboard_mode = 1\n"
                       "disable_fog = true")
    SUBS["halomesh"] = ('[sub_resource type="QuadMesh" id="halomesh"]\n'
                        "size = Vector2(52, 52)")
    SUBS["menubg"] = ('[sub_resource type="StyleBoxFlat" id="menubg"]\n'
                      "bg_color = Color(0.02, 0.02, 0.05, 0.60)")
    SUBS["menupanel"] = ('[sub_resource type="StyleBoxFlat" id="menupanel"]\n'
                         "bg_color = Color(0.05, 0.055, 0.1, 0.92)\n"
                         "border_width_left = 1\nborder_width_top = 1\n"
                         "border_width_right = 1\nborder_width_bottom = 1\n"
                         "border_color = Color(0.42, 0.38, 0.47, 1)\n"
                         "corner_radius_top_left = 8\ncorner_radius_top_right = 8\n"
                         "corner_radius_bottom_right = 8\ncorner_radius_bottom_left = 8\n"
                         "content_margin_left = 24.0\ncontent_margin_top = 18.0\n"
                         "content_margin_right = 24.0\ncontent_margin_bottom = 18.0")
    SUBS["env"] = ('[sub_resource type="Environment" id="env"]\n'
                   "background_mode = 2\n"
                   'sky = SubResource("sky")\n'
                   "background_color = Color(0.04, 0.05, 0.08, 1)\n"
                   "ambient_light_source = 2\n"
                   "ambient_light_color = Color(0.45, 0.5, 0.62, 1)\n"
                   "ambient_light_energy = 0.5\n"
                   "fog_enabled = true\n"
                   "fog_light_color = Color(0.135, 0.115, 0.24, 1)\n"
                   "fog_density = 0.016\n"
                   "fog_height_density = 0.05\n"
                   "fog_height_min = -4.0\n"
                   "fog_height_max = 9.0")


def infra_nodes():
    node('[node name="Stage01" type="Node3D" parent="."]' if False else
         '[node name="WorldEnvironment" type="WorldEnvironment" parent="."]',
         ['environment = SubResource("env")'])
    node('[node name="Sun" type="DirectionalLight3D" parent="."]',
         ["transform = Transform3D(0.866, -0.25, 0.433, 0, 0.866, 0.5, -0.5, -0.433, 0.75, 20, 10.548, 0)",
          "light_color = Color(0.71, 0.75, 1, 1)",
          "light_energy = 1.25",
          "shadow_enabled = true",
          # Shadow stability (Kazuo, 2026-12-01: "when i move the
          # camera, the shades change in a way it looks
          # unnatural"). All-default shadow settings meant PSSM
          # split boundaries popped hard as the view moved
          # (blend_splits off), shadows cut off at the 100 m
          # default distance, and default bias acne crawled on
          # the low-poly terrain. Blend the splits, fade the far
          # edge, cover the stage, steady the bias.
          "directional_shadow_blend_splits = true",
          "directional_shadow_max_distance = 160.0",
          "directional_shadow_fade_start = 0.9",
          "shadow_bias = 0.05",
          "shadow_normal_bias = 1.0"])
    node('[node name="Moon" type="MeshInstance3D" parent="."]',
         ["transform = Transform3D(1, 0, 0, 0, 1, 0, 0, 0, 1, 64, 44, -118)",
          "cast_shadow = 0",
          'material_override = SubResource("moonmat")',
          'mesh = SubResource("moonmesh")'])
    node('[node name="MoonHalo" type="MeshInstance3D" parent="."]',
         ["transform = Transform3D(1, 0, 0, 0, 1, 0, 0, 0, 1, 64, 44, -118)",
          "cast_shadow = 0",
          'material_override = SubResource("halomat")',
          'mesh = SubResource("halomesh")'])
    node('[node name="AudioManager" type="Node" parent="."]', ['script = ExtResource("am")'])
    node('[node name="CombatVfx" type="Node3D" parent="."]', ['script = ExtResource("cv")'])
    # Scorecard UI (stage_01.gd contract).
    node('[node name="ClearUI" type="CanvasLayer" parent="."]')
    node('[node name="Panel" type="PanelContainer" parent="ClearUI"]',
         ["visible = false", "offset_left = 370.0", "offset_top = 200.0",
          "offset_right = 910.0", "offset_bottom = 580.0"])
    node('[node name="VBox" type="VBoxContainer" parent="ClearUI/Panel"]',
         ["theme_override_constants/separation = 8"])
    node('[node name="Title" type="Label" parent="ClearUI/Panel/VBox"]',
         ['label_settings = SubResource("ls")', 'text = "STAGE 1 CLEAR — RANK C"',
          "horizontal_alignment = 1"])
    for nm, txt in (("Time", "TIME: 00:00"), ("Enemies", "ENEMIES: 0/12"),
                    ("Secrets", "SECRETS: 0/4"), ("Chests", "HIDDEN CHESTS: 0/9"),
                    ("Gold", "GOLD BANKED: 0"), ("Completion", "COMPLETION: 0%")):
        node(f'[node name="{nm}" type="Label" parent="ClearUI/Panel/VBox"]',
             [f'text = "{txt}"', "horizontal_alignment = 1"])
    node('[node name="PlayAgain" type="Button" parent="ClearUI/Panel/VBox"]',
         ['text = "Play Again"'])
    node('[node name="AmbientMotes" type="Node3D" parent="."]', ['script = ExtResource("am2")'])
    # Menu overlay (title + pause).
    node('[node name="MenuOverlay" type="CanvasLayer" parent="."]', ['script = ExtResource("mo")'])
    node('[node name="Vignette" type="ColorRect" parent="MenuOverlay"]',
         ["visible = false", "anchor_right = 1.0", "anchor_bottom = 1.0",
          "mouse_filter = 2", "color = Color(0.02, 0.02, 0.05, 0.55)"])
    node('[node name="Title" type="PanelContainer" parent="MenuOverlay"]',
         ["visible = false", "anchor_right = 1.0", "anchor_bottom = 1.0",
          'theme_override_styles/panel = SubResource("menubg")'])
    node('[node name="Scrim" type="TextureRect" parent="MenuOverlay/Title"]',
         ['texture = SubResource("tscrim")', "mouse_filter = 2",
          "expand_mode = 1", "stretch_mode = 0"])
    node('[node name="VBox" type="VBoxContainer" parent="MenuOverlay/Title"]',
         ["alignment = 1", "theme_override_constants/separation = 14"])
    node('[node name="GameTitle" type="TextureRect" parent="MenuOverlay/Title/VBox"]',
         ['texture = ExtResource("titlelogo")', "custom_minimum_size = Vector2(860, 416)",
          "mouse_filter = 2", "expand_mode = 1", "stretch_mode = 5"])
    node('[node name="Play" type="Button" parent="MenuOverlay/Title/VBox"]',
         ['text = "PLAY"'])
    node('[node name="SettingsBtn" type="Button" parent="MenuOverlay/Title/VBox"]',
         ['text = "SETTINGS"'])
    node('[node name="PadStatus" type="Label" parent="MenuOverlay/Title/VBox"]',
         ['text = "GAMEPAD: —"', "horizontal_alignment = 1"])
    node('[node name="PressStart" type="Label" parent="MenuOverlay"]',
         ["visible = false",
          "anchor_left = 0.5", "anchor_top = 1.0", "anchor_right = 0.5",
          "anchor_bottom = 1.0", "offset_left = -280.0", "offset_top = -76.0",
          "offset_right = 280.0", "offset_bottom = -44.0",
          "grow_horizontal = 2", "grow_vertical = 0", "mouse_filter = 2",
          'text = "PRESS A / ENTER TO START"', "horizontal_alignment = 1"])
    node('[node name="Pause" type="PanelContainer" parent="MenuOverlay"]',
         ["visible = false", "anchor_left = 0.5", "anchor_top = 0.5",
          "anchor_right = 0.5", "anchor_bottom = 0.5", "offset_left = -330.0",
          "offset_top = 0.0", "offset_right = 330.0", "offset_bottom = 0.0",
          "grow_vertical = 2",
          'theme_override_styles/panel = SubResource("menupanel")'])
    node('[node name="VBox" type="VBoxContainer" parent="MenuOverlay/Pause"]',
         ["theme_override_constants/separation = 10"])
    node('[node name="PausedLabel" type="Label" parent="MenuOverlay/Pause/VBox"]',
         ['text = "PAUSED"', "horizontal_alignment = 1"])
    node('[node name="Resume" type="Button" parent="MenuOverlay/Pause/VBox"]',
         ['text = "Resume"'])
    node('[node name="SettingsBtn" type="Button" parent="MenuOverlay/Pause/VBox"]',
         ['text = "Settings"'])
    node('[node name="Restart" type="Button" parent="MenuOverlay/Pause/VBox"]',
         ['text = "Restart Stage"'])
    node('[node name="ControlsHead" type="Label" parent="MenuOverlay/Pause/VBox"]',
         ['text = "— CONTROLS —"', "horizontal_alignment = 1"])
    node('[node name="ControlsGrid" type="GridContainer" parent="MenuOverlay/Pause/VBox"]',
         ["columns = 2", "theme_override_constants/h_separation = 26",
          "theme_override_constants/v_separation = 8"])
    node('[node name="Settings" type="PanelContainer" parent="MenuOverlay"]',
         ["visible = false", "anchor_left = 0.5", "anchor_top = 0.5",
          "anchor_right = 0.5", "anchor_bottom = 0.5", "offset_left = -320.0",
          "offset_top = -250.0", "offset_right = 320.0", "offset_bottom = 250.0",
          'script = ExtResource("mset")'])
    node('[node name="Body" type="VBoxContainer" parent="MenuOverlay/Settings"]',
         ["theme_override_constants/separation = 10"])


# ---------------------------------------------------------------- zones 1-4
def zone1():
    P = "Zone1"
    plain("Zone1", ".", "Node3D")
    D = "Zone1/Dressing"
    plain("Dressing", P, "Node3D")
    # Mausoleum landmark (KayKit crypt) NW of the plaza, facing SE.
    inst("Mausoleum", D, "hw_crypt", -40, H(-40, 7) - 0.1, 7, yaw=2.75)
    body_box("MausoleumBody", D, -40, H(-40, 7) + 2.5, 7, 6.4, 5.5, 8.4, yaw=2.75)
    # Starter pocket: lone gnarly tree + buried chest, fenced with a gap.
    inst("PocketTree", D, "hw_tree_dead_large", -47, H(-47, 21) - 0.2, 21, yaw=0.7)
    inst("ChestPocket", P, "bc", -49, H(-49, 15), 15, props=('relic_id = "flameblade"',))
    for i, z in enumerate((9.5, 13.5, 21.5, 25.5)):
        inst(uniq("PocketFence"), D, "hw_fence", -44, H(-44, z) - 0.1, z, yaw=math.pi / 2)
    body_box("PocketFenceBody", D, -44, H(-44, 17) + 0.9, 17, 0.6, 2.0, 17.5)
    # Courtyard fence ring with gaps at the gate (NE) and pocket (W).
    import random
    rng = random.Random(11)
    for k in range(18):
        ang = k * (2 * math.pi / 18)
        x, z = -34 + 11.5 * math.cos(ang), 16 + 11.5 * math.sin(ang)
        if 5.4 < ang < 5.75:      # gate opening toward (-26, 10)
            continue
        if 2.6 < ang < 3.6:       # pocket opening
            continue
        eid = "hw_fence_broken" if k % 5 == 3 else "hw_fence"
        inst(uniq("Fence"), D, eid, x, H(x, z) - 0.12, z, yaw=-ang + math.pi / 2)
    # Iron gate on the path NE.
    inst("CourtyardGate", D, "hw_arch_gate", -26, H(-26, 10) - 0.1, 10, yaw=-3.0)
    inst(uniq("GatePillar"), D, "hw_fence_pillar", -28.6, H(-28.6, 12.4) - 0.1, 12.4)
    inst(uniq("GatePillar"), D, "hw_fence_pillar", -23.2, H(-23.2, 7.4) - 0.1, 7.4)
    # Standing lanterns with real particle flames (the KayKit torch
    # model's built-in flat flame quad is retired — fire is particles).
    for i, (x, z) in enumerate(((-29, 21), (-39, 11), (-28.5, 15.5))):
        inst(uniq("Torch"), D, "hw_lantern_standing", x, H(x, z) - 0.05, z)
        inst(uniq("TorchFire"), D, "bf", x, H(x, z) + 0.74, z,
             props=["flame_scale = 0.55"])
    # Plaza dressing: graves, coffin, bench, pumpkins, breakables.
    seat(uniq("Grave"), D, "hw_gravestone", -43, 24, yaw=0.4)
    seat(uniq("Grave"), D, "hw_grave_A", -25, 24.5, yaw=-0.3)
    seat(uniq("Grave"), D, "hw_grave_B", -24.5, 6, yaw=0.9)
    seat(uniq("Grave"), D, "hw_gravemarker_A", -42, 27, yaw=0.2)
    seat(uniq("Grave"), D, "hw_gravemarker_B", -27, 27.5, yaw=-0.7)
    seat(uniq("Coffin"), D, "hw_coffin", -44.5, 19.5, yaw=1.2)
    seat(uniq("Bench"), D, "hw_bench", -31, 8.5, yaw=2.6)
    seat(uniq("Pumpkin"), D, "hw_pumpkin_orange_jackolantern", -36.5, 24.5)
    seat(uniq("Pumpkin"), D, "hw_pumpkin_orange_small", -25.8, 13)
    seat(uniq("Skull"), D, "hw_skull", -30, 18.5)
    scatter(D, -34, 16, 11, tufts=10, pebbles=4, bones=2)
    inst("ChestPlaza", P, "bc", -31, H(-31, 24), 24)
    for i, (x, z, v) in enumerate(((-36, 9, 0), (-29.5, 26, 1), (-41, 13.5, 0))):
        inst(uniq("Breakable"), P, "bp", x, H(x, z), z, props=[f"variant = {v}"])
    inst("Shrine1", P, "sh", -28, H(-28, 20), 20)
    # Enemies: 2 skeletons.
    inst(uniq("Skeleton"), P, "s", -31, H(-31, 13) + 0.3, 13)
    inst(uniq("Skeleton"), P, "s", -27, H(-27, 22) + 0.3, 22)


def zone2():
    P = "Zone2"
    plain("Zone2", ".", "Node3D")
    D = "Zone2/Dressing"
    plain("Dressing", P, "Node3D")
    # Three climbable mossy boulders (rubble with snug box collision).
    # Seated by the LOWEST terrain under the footprint, not the centre:
    # centre-seating left the downhill edge hanging in the air.
    for i, (x, z, yw) in enumerate(((-36, -8, 0.4), (-24, -18, 2.2), (-31, -24, 1.1))):
        hc = H(x, z)
        hmin = min(H(x + lx * math.cos(yw) + lz * math.sin(yw),
                     z - lx * math.sin(yw) + lz * math.cos(yw))
                   for lx in (-2.0, -1.0, 0.0, 1.0, 2.0)
                   for lz in (-0.85, 0.0, 0.85))
        sink = hc - hmin
        inst(uniq("Boulder"), D, "dg_rubble_large", x, hc - 0.5 - sink, z,
             yaw=yw, scale=(0.5, 0.5, 0.5))
        body_box(uniq("BoulderBody"), D, x, hc + 0.45 - sink, z, 3.6, 1.5, 1.6, yaw=yw)
    # Springboard terrace: a solid grounded stone mass (NOT a thin
    # jutting slab) whose flat tread launches the overlook jump.
    sx, sz = -19.5, -25.5
    base_y = H(sx, sz)
    # 2026-12-01 fly audit: the base mass hung over the pond-side
    # slope (footprint sink ~1.05 m centre-to-lowest), reading as a
    # floating rock shelf from below. Sunk 0.55 and stretched taller
    # (0.45 -> 0.62) so it roots into the hillside; the tread and its
    # collision are untouched.
    inst("SpringboardBase", D, "dg_rubble_large", sx, base_y - 1.17, sz,
         yaw=2.36, scale=(0.32, 0.62, 1.13))
    # The tread itself is a sculpted rock ledge now (no flat tile plank):
    # its footprint matches the collision box and it overlaps the base
    # mass, so the ledge reads as one grounded stone terrace.
    inst("Springboard", D, "dg_rubble_half", sx, base_y - 0.075, sz,
         yaw=2.36, scale=(0.65, 0.30, 1.2))
    body_box("SpringboardBody", D, sx, base_y + 0.8, sz, 2.6, 0.35, 3.6, yaw=2.36)
    # Coin arc over the springboard -> overlook jump.
    for ci in range(5):
        ct = ci / 4.0
        cx2 = -19.5 + 4.5 * ct
        cz2 = -25.5 - 4.5 * ct
        coin(P, cx2, H(cx2, cz2) + 1.5 + math.sin(ct * math.pi) * 1.0, cz2)
    # Overlook ledge: golden chest + lantern + fence posts.
    inst("ChestOverlook", P, "bc", -15, H(-15, -30), -30, props=('relic_id = "storm_boomerang"',))
    # Overlook lift (2026-12-01, Maximo moving ground): a stone slab
    # rising the ledge's south face from the bog's dry-rim shore to
    # the chest ledge — the rideable alternative to the springboard
    # bounce. Base and top come from the heightfield so it tracks
    # terrain edits. The shaft at (-15,-26.8) clears the fence post
    # at (-17.5,-27.5) by 1.4 m and the lantern at (-13.2,-28.6) by
    # 1.3 m (deck half-width 1.2). Timings: the "lift" tuning pair.
    lift_base_top = H(-15, -26.8) + 0.05
    lift_top = H(-15, -30) + 0.05
    inst(uniq("OverlookLift"), P, "mp", -15, lift_base_top - 0.175, -26.8,
         props=['profile = "lift"',
                f"offset = Vector3(0, {_num(lift_top - lift_base_top)}, 0)"])
    seat(uniq("Lantern"), D, "hw_lantern_standing", -13.2, -28.6)
    seat(uniq("Post"), D, "hw_fence_pillar", -17.5, -27.5)
    seat(uniq("Post"), D, "hw_fence_pillar", -12.5, -32)
    # Trees, graves, weeds, breakables.
    seat(uniq("Tree"), D, "hw_tree_dead_large", -41, -4, yaw=1.9, scale=(1.15, 1.15, 1.15))
    seat(uniq("Tree"), D, "hw_tree_dead_medium", -17, -16, yaw=0.3, scale=(1.25, 1.25, 1.25))
    seat(uniq("Tree"), D, "hw_tree_dead_medium", -38, -26, yaw=1.2, scale=(0.95, 0.95, 0.95))
    seat(uniq("Tree"), D, "hw_tree_dead_medium", -23, -3, yaw=2.8, scale=(1.05, 1.05, 1.05))
    for x, z, yw in ((-33, -19, 0.5), (-27, -8, -0.4), (-36, -13, 1.2),
                     (-22, -26, 0.1), (-40, -19, -0.9), (-25, -12, 2.0)):
        seat(uniq("Grave"), D, "hw_gravestone", x, z, yaw=yw)
    # (-23, -3.5) was (-28, -6) until the 2026-12-01 fly audit: that
    # seat sat 0.7 m from the route polyline — a stone tile square in
    # the middle of the dirt track. Moved off-path into the grass.
    for x, z in ((-23, -3.5), (-34, -22), (-21, -13), (-30, -27), (-37, -9), (-26, -29)):
        seat(uniq("Weeds"), D, "dg_floor_tile_small_weeds_A", x, z, sink=0.02)
    scatter(D, -30, -16, 13, tufts=16, pebbles=6, bones=3, skulls=1)
    for x, z, v in ((-28.5, -17.5, 1), (-33.5, -5.5, 0)):
        inst(uniq("Breakable"), P, "bp", x, H(x, z), z, props=[f"variant = {v}"])
    # Enemies: 3 skeletons + spitter + 3 ambush graves = 7.
    # (Crows removed 2026-12-01: WebGL render-load fix, Kazuo's call.)
    for x, z in ((-33, -10), (-26, -20), (-36, -17)):
        inst(uniq("Skeleton"), P, "s", x, H(x, z) + 0.3, z)
    inst(uniq("Spitter"), P, "sp", -20, H(-20, -9) + 0.3, -9)
    for x, z in ((-24, -6), (-38, -20), (-27, -27)):
        inst(uniq("Ambush"), P, "ag", x, H(x, z), z)


def _stone(parent, x, z, top, size=2.0, ped_w=None, base_extra=0.0):
    inst(uniq("Stone"), parent, "dg_floor_tile_small", x, top - 0.06, z,
         yaw=(x * 7.3) % 1.2)
    body_box(uniq("StoneBody"), parent, x, top - 0.3, z, size, 0.55, size)
    # Solid rock pedestal under the tread: a rubble mass running from
    # just under the tile down into the ground, so no stone ever reads
    # as a paper-thin plate floating on the hillside or the bog.
    ground = min(H(x, z), -1.62) if top < 0.5 else H(x, z)
    base = ground - (0.6 if top < 0.5 else 1.2) - base_extra
    sy = max((top - 0.12) - base, 0.4) / 3.5
    w = ped_w if ped_w is not None else (0.55 if top < 0.5 else 0.8)
    inst(uniq("StoneBase"), parent, "dg_rubble_half", x, base, z,
         yaw=(x * 3.1) % 1.5, scale=(w, sy, w))


def zone3():
    P = "Zone3"
    plain("Zone3", ".", "Node3D")
    D = "Zone3/Dressing"
    plain("Dressing", P, "Node3D")
    # Acid — ONLY in the bog, as ONE continuous pocket: a single disc
    # surface whose rim dives under the carved bowl's banks (no square
    # carpet edges, no dirt ridge slicing across the green).
    inst("AcidBog", P, "ac", -4, -1.25, -20, scale=(1.58, 1.0, 1.58))
    # Shoreline rocks ring the bog, breaking the rim line where the
    # acid dives under the banks.
    for a_deg, rr, s in ((15, 9.3, 0.42), (55, 8.9, 0.30), (95, 9.5, 0.48),
                         (140, 9.0, 0.34), (185, 9.4, 0.44), (225, 8.8, 0.28),
                         (265, 9.2, 0.40), (305, 9.0, 0.32), (340, 9.5, 0.46)):
        a = math.radians(a_deg)
        x, z = -4 + math.cos(a) * rr, -20 + math.sin(a) * rr
        seat(uniq("ShoreRock"), D, "dg_rubble_half", x, z, yaw=a * 2.0,
             sink=0.30, scale=(s, s * 0.75, s))
    # Main stepping-stone crossing (tops at -0.5).
    for x, z in ((-13, -18), (-9.5, -20.5), (-6, -19), (-2.5, -21.5), (1.5, -22.5)):
        _stone(D, x, z, -0.5)
        # One coin hovering over each stone: the trail pulls the
        # player across the acid line.
        coin(P, x, 0.7, z)
    # Bog ferry: a stone slab sliding the pond's south line, the
    # Maximo moving-ground alternative to hopping the stones. The
    # straight line from (-9.5,-20.5) to (2.5,-22.5) would run
    # through stones 2 and 4, so the route shifts south: from
    # (-11,-22.8) to (0.5,-24.8) it keeps >= 2.5 m from every stone
    # centre (the 2.4 m deck never clips a tread or its rubble
    # pedestal) and docks a step from stones 2 and 5. Deck top is
    # -0.52, level with the stones on purpose: the acid kill
    # volume reaches y -0.75 and a rider's capsule bottom floats
    # 0.05 above their feet, so any lower deck would kill its
    # passenger mid-ride. Timings: the "bog" tuning pair.
    inst(uniq("BogFerry"), P, "mp", -11.0, -0.52 - 0.175, -22.8,
         props=['profile = "bog"', "offset = Vector3(11.5, 0, -2)"])
    # Branch stones climbing the north cliff to the alcove shelf.
    # 2026-12-01 fly audit: on the steep face the standard pedestal
    # under-reached and the treads read as floating slabs — wider
    # (0.95) and deeper (+0.6) pedestals for this climb only; the
    # pond crossing stones are untouched.
    for x, z, top in ((-7.5, -26.5, 0.0), (-8.5, -28, 0.9), (-9.5, -29.5, 1.85),
                      (-10.3, -31, 2.8), (-10.8, -32.2, 3.75)):
        _stone(D, x, z, top, size=1.7, ped_w=0.95, base_extra=0.6)
    inst("ChestAlcove", P, "bc", -11.5, H(-11.5, -33.5), -33.5, props=('grants_extra_life = true',))
    seat(uniq("Lantern"), D, "hw_lantern_standing", -12.8, -31.8)
    # Crypt hut decor on the south shore + coffin + pumpkins.
    inst("BogHut", D, "hw_crypt", 1, H(1, -10.5) - 0.1, -10.5, yaw=0.5,
         scale=(0.55, 0.55, 0.55))
    body_box("BogHutBody", D, 1, H(1, -10.5) + 1.4, -10.5, 3.6, 3.0, 4.4, yaw=0.5)
    seat(uniq("Coffin"), D, "hw_coffin", 3.5, -13, yaw=0.8)
    seat(uniq("Pumpkin"), D, "hw_pumpkin_orange_jackolantern", -1.5, -12.5)
    seat(uniq("Ribcage"), D, "hw_ribcage", -8, -27.5)
    scatter(D, -2, -12, 5, tufts=4, pebbles=3, bones=1)
    seat(uniq("Tree"), D, "hw_tree_dead_large_decorated", -13, -14, yaw=0.5,
         sink=0.2, scale=(0.8, 0.8, 0.8))
    seat(uniq("Tree"), D, "hw_tree_dead_large_decorated", -1, -28, yaw=2.0,
         sink=0.25, scale=(0.95, 0.95, 0.95))
    # Enemies: 1 spitter (south-east shore, clear of the acid disc —
    # at (3,-14.5) its capsule rim dipped into the bog and it melted
    # at spawn) = 1.
    inst(uniq("Spitter"), P, "sp", 5.5, H(5.5, -13.5) + 0.3, -13.5)


def zone4():
    P = "Zone4"
    plain("Zone4", ".", "Node3D")
    D = "Zone4/Dressing"
    plain("Dressing", P, "Node3D")
    # Bell switches: T1 plain, T3 plunge-gated.
    inst("Bell1", P, "bs", 14, H(14, -20), -20)
    inst("Bell2", P, "bs", 28, H(28, -30), -30, props=["requires_plunge = true"])
    # Sealed gate on the ridge line + flanking walls and pillars.
    gy = H(30, -34)
    inst("SealedGate", P, "sg", 30, gy, -34, yaw=math.pi / 2)
    # Crypt Captain (Part 2): the Elite Keybearer stands on the
    # gate approach with the Belfry Key on his hip — the gate
    # opens for the key now, not the bells. The Soul vault
    # pedestal waits east of his post, dormant until both
    # terrace bells have rung (stage_01.gd wires the reveal).
    inst("Captain", P, "cc", 30, H(30, -30) + 0.3, -30)
    inst("SoulPedestal", P, "swp", 34, H(34, -30), -30)
    for x in (24.5, 35.5):
        wy = H(x, -34.5)
        inst(uniq("GateWall"), D, "dg_wall", x, wy - 0.4, -34.5)
        body_box(uniq("GateWallBody"), D, x, wy + 1.6, -34.5, 4.2, 4.4, 1.2)
    for x in (27.3, 32.7):
        py = H(x, -34.5)
        inst(uniq("GatePillar"), D, "dg_pillar", x, py - 0.4, -34.5)
        body_box(uniq("GatePillarBody"), D, x, py + 1.6, -34.5, 1.6, 4.4, 1.6)
    # Crest seal (Kazuo, 2026-12-01: he scrambled up the east
    # ridge shoulder, crossed the crest and dropped onto the
    # catacomb roof / behind the gate — the key gate was
    # bypassable). The ridge arms are "unclimbable" on paper, but
    # their feather shoulders + the mantle make a diagonal
    # scramble line on both flanks. Tall blockers now run the
    # crest behind the visible walls: west junction, the east
    # shoulder (the proven scramble line), and the east arm.
    # They top out at 12.5, above the 11.0 crest, and stay buried
    # in the ridge along the crest itself.
    body_box(uniq("CrestSeal"), D, 18, 8.0, -34.8, 9.5, 9.0, 4.6)
    body_box(uniq("CrestSeal"), D, 36.5, 8.0, -33.5, 5.0, 9.0, 4.6)
    body_box(uniq("CrestSeal"), D, 42.25, 8.0, -36.8, 7.0, 9.0, 4.8)
    body_box(uniq("CrestSeal"), D, 49.5, 8.0, -38.6, 7.5, 9.0, 4.8)
    # Crooked fence dressing along the east arm's south edge, so
    # the seal reads as a boundary, not an invisible wall.
    for fx, fz, fyaw in ((38.5, -32.6, 0.5), (41.5, -34.0, 0.35),
                         (44.5, -35.4, 0.3)):
        seat(uniq("CrestFence"), D, "hw_fence", fx, fz, yaw=fyaw, sink=0.35)
    # Terrace east rim seal (same Kazuo report, probe-verified
    # 2026-12-01): from tier 3 he could walk east off the rim and
    # drop into the undesigned valley strip between the terrace
    # and the catacomb mesa — the slope his screenshot showed.
    # A blocker runs the rim from the crest seal north to the
    # tier-2 feather; the pedestal (34,-30) stays reachable from
    # the west, the Captain's arena is untouched.
    body_box(uniq("RimSeal"), D, 36.5, 5.5, -27.5, 1.2, 13.0, 13.5)
    for fz in (-33.5, -30.5, -27.5, -24.5):
        seat(uniq("RimFence"), D, "hw_fence", 34.6, fz, yaw=math.pi / 2,
             sink=0.3)
    # Ridge crest dressing (rocks on the progression ridge).
    for x, z in ((16, -35.5), (21, -33.5), (40, -36.5), (48, -38.5)):
        seat(uniq("RidgeRock"), D, "dg_rubble_half", x, z, sink=0.8)
    # Crooked iron fence + gnarled trees along the bog's north rim
    # crest (visual only — the crest is unclimbable by design).
    for x in (-4.0, 0.5, 5.0, 9.5, 14.0):
        seat(uniq("RimFence"), D, "hw_fence", x, -35.2, sink=0.18)
    seat(uniq("RimTree"), D, "hw_tree_dead_medium", 18, -36.5, yaw=1.1, scale=(1.3, 1.3, 1.3))
    seat(uniq("RimTree"), D, "hw_tree_dead_medium", -8, -36, yaw=2.2, scale=(1.2, 1.2, 1.2))
    # Undercroft pit: chest, ambush, entry pillars, exit steps east.
    inst("ChestUndercroft", P, "bc", 14.5, H(14.5, -7.5), -7.5)
    inst(uniq("Ambush"), P, "ag", 18, H(18, -4.5), -4.5)
    seat(uniq("PitPillar"), D, "dg_pillar", 12.5, -9.5)
    seat(uniq("PitPillar"), D, "dg_pillar", 19.5, -9.5)
    seat(uniq("Lantern"), D, "hw_lantern_standing", 16, -10.5)
    for i, (x, top) in enumerate(((19.8, -0.75), (21.2, 0.0), (22.6, 0.75))):
        inst(uniq("PitStep"), D, "dg_floor_tile_small", x, top - 0.06, -6)
        body_box(uniq("PitStepBody"), D, x, top - 0.3, -6, 1.6, 0.55, 2.2)
        # 2026-12-01 fly audit: the steps were thin tiles with air
        # beneath (collision only) — cantilevered off the pit wall.
        # Give each a _stone-style rubble pedestal down to the pit
        # floor so they read as rock ledges.
        pbase = H(x, -6) - 0.6
        psy = max((top - 0.12) - pbase, 0.4) / 3.5
        inst(uniq("PitStepBase"), D, "dg_rubble_half", x, pbase, -6,
             yaw=(x * 3.1) % 1.5, scale=(0.55, psy, 0.55))
    seat(uniq("Bones"), D, "hw_ribcage", 13, -4)
    # Terraces dressing.
    # (13.5,-25.5) yaw -0.9 was (12,-23) yaw 0.6 until the 2026-12-01
    # fly audit: 1.4 m off the shore->terrace path and nearly
    # edge-on to it, the stone read as a stray white post standing
    # in the track. Moved off-path and turned to face the route.
    seat(uniq("Grave"), D, "hw_gravestone", 13.5, -25.5, yaw=-0.9)
    seat(uniq("Grave"), D, "hw_grave_A", 24.5, -27, yaw=-0.5)
    seat(uniq("Grave"), D, "hw_gravemarker_B", 30, -24.5, yaw=1.4)
    seat(uniq("Tree"), D, "hw_tree_dead_medium", 20, -27.5, yaw=2.4, scale=(1.2, 1.2, 1.2))
    scatter(D, 21, -21, 10, tufts=10, pebbles=5, bones=2)
    for x, z, v in ((23, -18.5, 0), (16.5, -26.5, 1)):
        inst(uniq("Breakable"), P, "bp", x, H(x, z), z, props=[f"variant = {v}"])
    inst("Shrine2", P, "sh", 22, H(22, -21.5), -21.5)
    # Enemies: 2 boneguards + 1 skeleton + 1 spitter + the Crypt
    # Captain (+1 ambush above) = 6.
    inst(uniq("Boneguard"), P, "g", 16, H(16, -22) + 0.3, -22)
    inst(uniq("Boneguard"), P, "g", 26, H(26, -28) + 0.3, -28)
    inst(uniq("Skeleton"), P, "s", 22, H(22, -24) + 0.3, -24)
    inst(uniq("Spitter"), P, "sp", 30, H(30, -27) + 0.3, -27)


# ---------------------------------------------------------------- zone 5
def _wall_seg(parent, x, z, along_z, kind):
    """One 4 m dungeon wall segment on the interior floor (Y 6)."""
    yaw = math.pi / 2 if along_z else 0.0
    if kind == "S":
        inst(uniq("SecretWall"), "Zone5", "sw", x, 6.0, z, yaw=yaw)
        return
    # "D" (a passage) renders wall_doorway_sides - a stone frame
    # with a REAL hole (0/20 doorway-zone triangle coverage,
    # render-verified). Two earlier picks failed the same way:
    # wall_doorway carries a shut wooden door leaf, and
    # wall_arched - despite the name - is a FILLED bricked-arch
    # panel (20/20 coverage): passages wearing it were physically
    # open but looked bricked up, and Kazuo stood in front of the
    # catacombs entrance at 23:02 on 2026-11-30 reporting "its
    # blocked". A passage must LOOK like a passage.
    # "A" (a solid wall with arch relief) now renders plain
    # dg_wall: a bricked arch still reads as a door, so solid
    # walls must not wear one either.
    eid = {"W": "dg_wall", "D": "dg_wall_doorway_sides", "A": "dg_wall",
           "C": "dg_wall_cracked"}[kind]
    inst(uniq("Wall"), parent, eid, x, 6.0, z, yaw=yaw)
    if kind in ("W", "A", "C"):
        if along_z:
            body_box(uniq("WallBody"), parent, x, 8.0, z, 1.2, 4.4, 4.2)
        else:
            body_box(uniq("WallBody"), parent, x, 8.0, z, 4.2, 4.4, 1.2)


def _tile(parent, eid, x, y, z, yaw=0.0):
    inst(uniq("Tile"), parent, eid, x, y, z, yaw=yaw)


def zone5():
    P = "Zone5"
    plain("Zone5", ".", "Node3D")
    D = "Zone5/Dressing"
    plain("Dressing", P, "Node3D")
    # Floor slab collision (tops at Y 6.0) under the whole building. The
    # trap room slab is split around a pit (floor top 4.4, one step at 5.2)
    # that the trap floor drops the player into; ChestTrap sits in the pit.
    for cx, cz, sx, sz in ((28, -62, 18, 18), (31, -47, 8, 15),
                           (18.7, -60, 2.6, 6), (12.8, -60, 1.6, 6),
                           (40, -60, 10, 6), (43, -56, 15, 6), (30, -40, 30, 3),
                           (42, -46.3, 14, 13.4)):
        body_box(uniq("FloorSlab"), D, cx, 5.7, cz, sx, 0.6, sz)
    body_box(uniq("PitFloor"), D, 15.5, 4.1, -60, 4.6, 0.6, 4.6)
    # Trap pit dressing + exit (Kazuo, 2026-12-01: the pit read as
    # a dark rectangular void and he "cant easily get out"). The
    # old exit was ONE invisible 0.8 m step (collision only). The
    # exit is now a stone RAMP up the east side (4.4 -> 6.0 over a
    # 4.0 m run, ~22 deg): steps do not work here — a CharacterBody
    # has no step-up and mantle is airborne-only, so even a 0.15 m
    # face stops the knight (probe-verified). A floor tile, a
    # candle by the ramp foot and rubble dress the pit floor.
    _tile(D, "dg_floor_tile_large", 15.5, 4.37, -60)
    ramp(uniq("PitRamp"), D, 15.4, 5.05, -60, 4.3, 0.3, 2.2, roll=0.38)
    inst(uniq("PitCandle"), D, "dg_candle_triple", 17.0, 4.4, -58.3)
    inst(uniq("PitRubble"), D, "dg_rubble_half", 14.6, 4.35, -61.6,
         yaw=0.7, scale=(0.7, 0.55, 0.7))
    # Roof collision over the whole building (tiles are visual
    # only). The slab's underside must sit BELOW the 9.8 ceiling
    # visual: at the old 10.25 centre (10.0 underside) the camera
    # spring arm legally parked at ~9.9 — above the ceiling mesh,
    # under the slab — and the hall rendered its roof from inside
    # (Kazuo's see-through ceiling, 2026-12-01). 9.5 centre puts
    # the underside at 9.25, so the boom always stays in the room.
    body_box(uniq("RoofSlab"), D, 30, 9.5, -55, 36, 0.5, 34)
    # Roof guard: the roof is NOT a playground (Kazuo, 2026-12-01).
    # Probes proved two live climbs: the gate-crest gap over the
    # facade, and a running mantle off deck S1 onto the east edge.
    # One invisible solid fills the whole roof volume (9.6..13.0)
    # so no edge, slot or corner of it can be stood on; its south
    # face overlaps the facade wall row, closing the slot between
    # the wall tops and the RoofSlab's south edge.
    body_box("RoofGuard", D, 30, 11.3, -56.6, 37, 3.4, 34.8)
    # Ceiling visual (see ceilmesh note): solid dark slab under the
    # roof tiles so the interior reads as roofed from inside.
    node('[node name="Ceiling" type="MeshInstance3D" parent="Zone5/Dressing"]',
         ["transform = " + xform(30, 9.8, -55),
          'material_override = SubResource("ceilmat")',
          'mesh = SubResource("ceilmesh")'])
    # Wall runs (see floor plan in the header notes of this build).
    for x, kind in ((22, "W"), (26, "W"), (30, "D"), (34, "W")):   # hall south
        _wall_seg(D, x, -54, False, kind)
    for x, kind in ((22, "W"), (26, "A"), (30, "W"), (34, "W")):   # hall north
        _wall_seg(D, x, -70, False, kind)
    for z, kind in ((-56, "W"), (-60, "D"), (-64, "W"), (-68, "W")):  # hall west
        _wall_seg(D, 20, z, True, kind)
    for z, kind in ((-56, "D"), (-60, "S"), (-64, "W"), (-68, "W")):  # hall east
        _wall_seg(D, 36, z, True, kind)
    for z in (-42, -46, -50):  # entry corridor sides
        _wall_seg(D, 28, z, True, "W")
        # East side pushed 32 -> 34 (same Kazuo report as the
        # exit corridor: 2.8 m was too tight for the camera).
        _wall_seg(D, 34, z, True, "C" if z == -42 else "W")
    for x in (28, 34):  # plugs where the corridor meets the hall wall
        inst(uniq("WallPlug"), D, "dg_wall_half", x, 6.0, -52, yaw=math.pi / 2)
        body_box(uniq("WallPlugBody"), D, x, 8.0, -53, 1.2, 4.4, 2.2)
    for x, kind in ((18, "W"), (22, "W"), (26, "A"), (30, "D"), (34, "A"),
                    (38, "W"), (42, "W"), (46, "W")):  # facade
        _wall_seg(D, x, -40, False, kind)
    for x in (14, 18):  # trap room north + south
        _wall_seg(D, x, -62, False, "W")
        _wall_seg(D, x, -58, False, "A" if x == 18 else "W")
    _wall_seg(D, 12, -60, True, "W")  # trap room west
    # Trap pit west FOUNDATION wall: the upper wall starts at the
    # room floor (Y 6) but the pit floor is 4.4 and the mesa
    # feathers away west of the building, so the pit's west side
    # was open air below Y 6 — from outside you could see straight
    # into the pit, and the chest's orange dirt seal read as a
    # floating orange disc (Kazuo, 2026-12-01). This second
    # segment runs from below the pit floor up into the upper
    # wall, closing the sightline.
    inst(uniq("Wall"), D, "dg_wall", 12, 2.8, -60, yaw=math.pi / 2)
    body_box(uniq("WallBody"), D, 12, 4.8, -60, 1.2, 4.4, 4.2)
    # Same closure on the pit's south face: a high camera's
    # sightline grazed under the rim slab's south edge and under
    # the south wall (which also starts at Y 6) into the pit.
    for fx in (14, 18):
        inst(uniq("Wall"), D, "dg_wall", fx, 2.8, -58)
        body_box(uniq("WallBody"), D, fx, 4.8, -58, 4.2, 4.4, 1.2)
    for x in (38, 42):  # nook north
        _wall_seg(D, x, -62, False, "W")
    _wall_seg(D, 44, -60, True, "W")  # nook east
    for x, kind in ((38, "W"), (42, "W"), (46, "W")):  # exit corridor north (shared with nook south)
        _wall_seg(D, x, -58, False, kind)
    # Exit corridor south wall REMOVED (Kazuo, 2026-12-01: the
    # corridor was a 2.8 m tunnel his camera arm (5.3 m) could
    # never extend in — the whole passage played jammed into
    # the knight's helmet, "unnatural, should have more
    # space"). The corridor now merges with the unused strip
    # beside it into one chamber between the hall door and the
    # exit arch; the floor slab list and tile grid below pave
    # the merged half.
    inst(uniq("ExitArch"), D, "dg_wall_doorway_sides", 49, 6.0, -56, yaw=math.pi / 2)
    # Chamber east wall (probe-verified hole, 2026-12-01: the
    # arch frame was the ONLY thing at x 49 — eastward rays at
    # z -48/-52 left the building unobstructed, out onto the
    # gorge rim slope at y 1-4. The widened chamber inherited
    # the opening; the old corridor never reached it.) Segs
    # run from the facade corner to the arch posts; the arch
    # passage itself stays open.
    for z in (-41, -45, -49, -53):  # chamber east
        _wall_seg(D, 49, z, True, "W")
    # Floor + roof tiles.
    grid = [(x, z) for x in (22, 26, 30, 34) for z in (-56, -60, -64, -68)]
    grid += [(30, z) for z in (-42, -46, -50)]
    grid += [(34, z) for z in (-42, -46, -50)]
    grid += [(x, z) for x in (38, 42, 46) for z in (-52, -48, -44)]
    grid += [(x, -60) for x in (14, 18, 38, 42)]
    grid += [(x, -56) for x in (38, 42, 46)]
    grid += [(x, -40) for x in (18, 22, 26, 30, 34, 38, 42)]
    for x, z in grid:
        if not (x == 14 and z == -60):  # trap panel covers this square
            _tile(D, "dg_floor_tile_large", x, 5.97, z)
    # Roof: ONE crypt-stone slab over the building footprint, not
    # a fill of dg_floor_tile_large — the pale hex pavers read as
    # a lavender patio from any high camera (Kazuo, 2026-12-01:
    # same complaint as the bridge deck). The slab sits on the
    # RoofSlab collision (top 9.75) with a low parapet lip so the
    # edge reads as a built mausoleum roof, not a floating plane.
    csg_box(uniq("CatacombRoof"), D, 30, 9.9, -56.4, 34.5, 0.3, 33.7)
    csg_box(uniq("CatacombRoofLip"), D, 30, 10.2, -39.8, 34.5, 0.9, 0.4)
    csg_box(uniq("CatacombRoofLip"), D, 30, 10.2, -72.95, 34.5, 0.9, 0.4)
    csg_box(uniq("CatacombRoofLip"), D, 12.8, 10.2, -56.4, 0.4, 0.9, 33.7)
    csg_box(uniq("CatacombRoofLip"), D, 47.2, 10.2, -56.4, 0.4, 0.9, 33.7)
    # Facade pillars + torches.
    for x in (27, 33):
        inst(uniq("FacadePillar"), D, "dg_pillar", x, 5.9, -38.6)
    for x in (26, 34):
        inst(uniq("FacadeTorch"), D, "dg_torch_mounted", x, 7.9, -39.2)
        inst(uniq("FacadeFire"), D, "bf", x, 8.6, -38.9, props=["flame_scale = 0.85"])
    # Interior torches (mounted) + particle flames sized to engulf the
    # model's small built-in flame quad.
    # Door torches: every zone-5 passage gets a lit torch beside it
    # on each room side - inside the dark catacombs a doorway is
    # otherwise the same grey as the wall around it (Kazuo,
    # 2026-11-30 23:10: "i cant see wheres the door"). The last
    # seven entries flank: facade door (corridor side), hall south
    # door (both sides), hall west door (trap side; hall side is
    # the first entry), hall east door (both sides), exit arch
    # (both corridor walls).
    for x, y, z, yw, fx, fz in ((20.4, 8.2, -57, 1.57, 20.9, -57),
                                (35.6, 8.2, -67, -1.57, 35.1, -67),
                                (26, 8.2, -69.6, 3.14, 26, -69.1),
                                (28.4, 8.0, -46, 1.57, 28.9, -46),
                                (33.6, 8.0, -42.2, -1.57, 33.1, -42.2),
                                (27.9, 8.0, -54.5, 3.14, 27.9, -55.0),
                                (32.1, 8.0, -53.5, 0.0, 32.1, -53.0),
                                (19.6, 8.0, -62.1, -1.57, 19.1, -62.1),
                                (35.6, 8.0, -58.1, -1.57, 35.1, -58.1),
                                (36.4, 8.0, -53.9, 1.57, 36.9, -53.9),
                                (48.4, 8.0, -54.2, -1.57, 47.9, -54.2),
                                (47.5, 8.0, -57.6, 3.14, 47.5, -57.1)):
        inst(uniq("Torch"), D, "dg_torch_mounted", x, y, z, yaw=yw)
        inst(uniq("TorchFire"), D, "bf", fx, y + 0.45, fz, props=["flame_scale = 0.8"])
    # Hall dressing.
    for x, z in ((21.2, -55.2), (34.8, -55.2), (21.2, -68.8), (34.8, -68.8)):
        inst(uniq("HallPillar"), D, "dg_pillar", x, 6.0, z)
    inst(uniq("Banner"), D, "dg_banner_patternA_red", 30, 6.3, -69.4, yaw=math.pi)
    inst(uniq("Rubble"), D, "dg_rubble_half", 22.5, 5.7, -67.5, yaw=0.8,
         scale=(0.7, 0.7, 0.7))
    inst(uniq("Candles"), D, "dg_candle_triple", 24, 6.0, -57)
    inst(uniq("Candles"), D, "dg_candle_triple", 13.0, 6.0, -61)
    # Readability pass (Kazuo, 2026-11-30 23:27: "the design of
    # that place makes it difficult to see what's going on").
    # The interior had light only ON its walls; the floor where
    # fights happen sat at mean luminance ~42/255 with a quarter
    # of the frame near-black. Standing lanterns (the zone-6 deck
    # pattern) now pool warm light on the floor of every room,
    # and candle pairs mark every doorway threshold at floor
    # level, so the route reads at a glance while running it.
    for x, z in ((25, -58.5), (35, -65.5), (28.7, -47), (43, -57.7),
                 (19, -58.6), (38.8, -61.5)):
        inst(uniq("CryptLantern"), D, "hw_lantern_standing", x, 6.0, z)
        inst(uniq("CryptFire"), D, "bf", x, 6.74, z,
             props=["flame_scale = 0.55"])
    for x, z in ((28.5, -41.3), (31.5, -41.3), (28.4, -55.6),
                 (31.6, -55.6), (21.1, -58.2), (21.1, -61.8),
                 (34.9, -54.3), (34.9, -57.7), (47.9, -54.6),
                 (47.9, -57.4)):
        inst(uniq("DoorCandles"), D, "dg_candle_triple", x, 6.0, z)
    # Red banners as room landmarks on the hall's side walls -
    # every wall in here was the same grey brick.
    inst(uniq("Banner"), D, "dg_banner_patternA_red", 20.5, 6.3, -66, yaw=math.pi / 2)
    inst(uniq("Banner"), D, "dg_banner_patternA_red", 35.5, 6.3, -66, yaw=-math.pi / 2)
    inst(uniq("Coffin"), D, "hw_coffin", 33, 6.0, -67.5, yaw=0.4)
    inst(uniq("GoldChestDecor"), D, "dg_chest_gold", 42.5, 6.0, -58.8, yaw=-0.7)
    # Gameplay: lockdown, trap room, secret nook, chests, enemies.
    plain("AmbushLockdown", P, "Node3D", 30, 6.0, -62, props=['script = ExtResource("lk")'])
    inst("ChestTrap", P, "bc", 13.9, 4.4, -58.3)
    inst(uniq("TrapFloor"), P, "tp", 15.5, 6.02, -60)
    inst(uniq("Ambush"), P, "ag", 13.2, 6.0, -58.9)
    inst("ChestNook", P, "bc", 40, 6.0, -60)
    inst(uniq("Skeleton"), P, "s", 30, 6.3, -46)
    inst(uniq("Skeleton"), P, "s", 24, 6.3, -66)
    inst(uniq("Boneguard"), P, "g", 44, 6.3, -56)
    # Checkpoint at the crypt exit arch: late-stage deaths no
    # longer force the full crypt walkback from Shrine2.
    inst("Shrine4", P, "sh", 41.5, 6.0, -51.5)


# ---------------------------------------------------------------- zone 6
def _deck(parent, cx, cz, dx, dz, top):
    yaw = math.atan2(dx, dz)
    length = math.hypot(dx, dz) + 1.2
    body_box(uniq("DeckBody"), parent, cx, top - 0.25, cz, 4.4, 0.5, length, yaw=yaw)
    # Bridge rework v2 (2026-12-01, Kazuo: v1's KayKit hex tiles
    # read as lavender bathroom tile; the CSG-cobble stone version
    # read as flat grey concrete — "doesnt look natural"). The
    # crossing is now a timber plank bridge, the material
    # Ps2Materials reserves for Bridge* CSG: individual planks
    # with gaps and deterministic seating jitter, edge beams, and
    # a post-and-rail fence, carried on the cliff-rock piers.
    side_x, side_z = math.cos(yaw), -math.sin(yaw)
    fwd_x, fwd_z = math.sin(yaw), math.cos(yaw)
    n = max(3, int(length / 0.92))
    for i in range(n):
        t = -length / 2 + (i + 0.5) * (length / n)
        jx = ((i * 37) % 5 - 2) * 0.008
        jy = ((i * 53) % 5 - 2) * 0.006
        px = cx + fwd_x * t + side_x * jx
        pz = cz + fwd_z * t + side_z * jx
        csg_box(uniq("BridgePlank"), parent, px, top - 0.09 + jy, pz,
                4.4, 0.18, length / n - 0.07,
                yaw=yaw + ((i * 29) % 5 - 2) * 0.004)
    for side in (-1, 1):
        bx = cx + side_x * side * 1.95
        bz = cz + side_z * side * 1.95
        csg_box(uniq("BridgeBeam"), parent, bx, top - 0.32, bz,
                0.34, 0.3, length, yaw=yaw)
    post_ts = [-length / 2 + 0.3, length / 2 - 0.3]
    if length > 7.0:
        post_ts.insert(1, 0.0)
    for side in (-1, 1):
        bx = cx + side_x * side * 2.02
        bz = cz + side_z * side * 2.02
        for t in post_ts:
            px = bx + fwd_x * t
            pz = bz + fwd_z * t
            csg_box(uniq("BridgePost"), parent, px, top + 0.5, pz,
                    0.3, 1.16, 0.3, yaw=yaw, collide=True)
        for ry in (0.62, 1.0):
            csg_box(uniq("BridgeRail"), parent, bx, top + ry, bz,
                    0.14, 0.15, length - 0.4, yaw=yaw, collide=True)
    for f in (0.22, 0.78):
        px = cx - dx / 2 + dx * f
        pz = cz - dz / 2 + dz * f
        pier_top = top - 0.5
        pier_bot = -3.6
        csg_box(uniq("CliffPier"), parent, px, (pier_top + pier_bot) / 2, pz,
                2.3, pier_top - pier_bot, 2.3, yaw=yaw)
        csg_box(uniq("CliffPierBase"), parent, px, -3.15, pz,
                3.1, 0.9, 3.1, yaw=yaw)


def zone6():
    P = "Zone6"
    plain("Zone6", ".", "Node3D")
    D = "Zone6/Dressing"
    plain("Dressing", P, "Node3D")
    # S1 is GONE (Kazuo, 2026-12-02: "the bridge is too close
    # from the castle... it's barely able to get out from
    # there"). The old timber deck's near corner overhung the
    # crypt's ExitArch: leaving meant squeezing under the
    # deck (1.5 m headroom) and mantling its 2.0 m end wall
    # in a pocket between the wall and the gorge. In its
    # place, a stone CAUSEWAY climbs from the arch threshold
    # (49.2, 6.0, -56.2) diagonally to S2's end edge
    # (54.24, 8.75, -60.95): 21.6 degrees of honest slope —
    # the only climb a knight with no step-up can walk —
    # 3.4 m wide, pier-carried over the gorge slope, flush
    # with S2's deck at the top. Stone at a stone castle's
    # door also reads right where the timber read wrong.
    # Pitch sign follows the Ry@Rx basis: the +Z end rises
    # when pitch < 0 (probe-verified against the built scene).
    ramp(uniq("Causeway"), D, 51.72, 6.54, -58.58, 3.4, 1.8, 8.5,
         yaw=2.326, pitch=-0.378)
    csg_box(uniq("CliffPier"), D, 50.95, 4.1, -57.85, 2.2, 2.6, 2.2,
            yaw=2.326)
    csg_box(uniq("CliffPier"), D, 52.69, 3.4, -59.49, 2.4, 6.4, 2.4,
            yaw=2.326)
    _deck(D, 56.05, -64.65, 3.1, -6.3, 8.75)  # S2
    _deck(D, 60.6, -73.7, 1.2, -3.0, 9.5)  # S3
    # Two moving platforms hop the S2->S3 gap (explicit custom
    # timings, the RollingBell props pattern).
    inst(uniq("Ferry"), P, "mp", 58.3, 9.15, -69.3,
         props=["offset = Vector3(0.65, 0, -1.2)",
                "cycle_time = 3.5", "dwell_time = 0.4"])
    inst(uniq("Ferry"), P, "mp", 59.6, 9.15, -71.4,
         props=["offset = Vector3(0.65, 0, -1.2)",
                "cycle_time = 3.5", "dwell_time = 0.4"])
    # (The gorge has no lift: it is a death basin by design — its
    # kill volume covers the floor and every fall into it exceeds
    # the 8 m lethal-fall height, so a rescue lift could never be
    # reached alive. The lift lives at the Zone 2 overlook instead;
    # see zone2.)
    # Rolling bell patrols the causeway: it starts at the
    # top (S2's end) and bowls down to the crypt door — the
    # climb's timed hazard now that S1's deck is gone.
    inst("RollingBell", P, "rb", 54.24, 9.3, -60.95,
         props=["from_pos = Vector3(54.24, 9.3, -60.95)",
                "to_pos = Vector3(49.2, 6.55, -56.2)",
                "speed = 5.0", "pause_seconds = 3.0"])
    # Lantern pools at the deck corners: the gauntlet glows goal-ward.
    for x, z, top in ((52.26, -61.92, 8.75), (56.4, -68.8, 8.75), (61.5, -71.6, 9.5)):
        inst(uniq("DeckLantern"), D, "hw_lantern_standing", x, top - 0.03, z)
        inst(uniq("DeckFire"), D, "bf", x, top + 0.74, z,
             props=["flame_scale = 0.55"])
    # Spitter pillar west of the causeway.
    py = H(48.5, -62)
    inst(uniq("SpitterPillar"), D, "dg_pillar", 48.5, py - 0.2, -62,
         scale=(1.4, 0.55, 1.4))
    inst(uniq("Spitter"), P, "sp", 48.5, py + 2.1, -62)
    # Gorge rim dressing.
    for x, z in ((50, -69.5), (62.5, -59), (49.5, -60)):
        seat(uniq("RimRock"), D, "dg_rubble_half", x, z, sink=0.7)
    # The Quake Plunge chest crowns the S2 deck (its skeleton
    # guards it): relic spikes now pace Z1 -> Z2 -> Z6 instead of
    # ending at 57% of the stage.
    inst("ChestDeck", P, "bc", 57.3, 8.75, -67.2, props=('relic_id = "quake_plunge"',))
    # Coin trail up the causeway from the crypt door to S2
    # (surface + ~0.85, vacuum pickup does the rest).
    for bx, by, bz in ((47.6, 6.9, -56.3), (49.78, 7.15, -56.75),
                       (50.8, 7.7, -57.71), (51.82, 8.25, -58.67),
                       (52.84, 8.8, -59.63), (53.85, 9.35, -60.59)):
        coin(P, bx, by, bz)
    # Enemies: 2 skeletons on decks + spitter above = 3.
    inst(uniq("Skeleton"), P, "s", 56.05, 9.05, -64.65)
    inst(uniq("Skeleton"), P, "s", 60.6, 9.8, -73.7)


# ---------------------------------------------------------------- zone 7
def zone7():
    P = "Zone7"
    plain("Zone7", ".", "Node3D")
    D = "Zone7/Dressing"
    plain("Dressing", P, "Node3D")
    cx, cz = 62.0, -76.0
    # Battlement ring (N/E/W arcs; the gorge guards the south).
    # Segments every 17.5 degrees: at the original 35-degree
    # spacing the 4.2 m walls sat 6.4 m apart, leaving ~2.2 m
    # see-through gaps at every joint (Kazuo, 2026-12-01: "i see
    # spaces between the walls"). Now the joints overlap ~1 m
    # and each carries a buttress pillar.
    for deg in (-140, -122.5, -105, -87.5, -70, -52.5, -35,
                35, 52.5, 70, 87.5, 105, 122.5, 140):
        a = math.radians(deg)
        x = cx + 10.5 * math.sin(a)
        z = cz - 10.5 * math.cos(a)
        y = H(x, z)
        inst(uniq("Battlement"), D, "dg_wall", x, y - 0.5, z, yaw=-a)
        body_box(uniq("BattlementBody"), D, x, y + 1.2, z, 4.2, 3.6, 1.2,
                 yaw=-a)
    for deg in (-131.25, -113.75, -96.25, -78.75, -61.25, -43.75,
                43.75, 61.25, 78.75, 96.25, 113.75, 131.25):
        a = math.radians(deg)
        x = cx + 10.5 * math.sin(a)
        z = cz - 10.5 * math.cos(a)
        inst(uniq("BattlementPillar"), D, "dg_pillar", x, H(x, z) - 0.5, z)
    # Belfry tower kitbash: two stone tiers + arched belfry + tile cap.
    ty = H(62, -86) - 0.2
    for x, z, yw in ((62, -88.3, 0), (62, -83.7, 0), (64.3, -86, math.pi / 2),
                     (59.7, -86, math.pi / 2)):
        inst(uniq("TowerWall"), D, "dg_wall", x, ty, z, yaw=yw)
        inst(uniq("TowerArch"), D, "dg_wall_arched", x, ty + 4.0, z, yaw=yw)
        inst(uniq("TowerArch"), D, "dg_wall_arched", x, ty + 8.0, z, yaw=yw)
    for x, z in ((59.9, -88.1), (64.1, -88.1), (59.9, -83.9), (64.1, -83.9)):
        inst(uniq("TowerPillar"), D, "dg_pillar", x, ty, z)
    # Tower cap: three STEPPED slabs, not four flat floor tiles —
    # the flat 8x8 tile plane floated over the 5.2 m tower like a
    # stray disc and the bare beacon flame on it read as a glitch
    # speck (Kazuo: "the thing at the top of the tower looks
    # weird", 2026-12-01). The flame now burns inside the top
    # arch, a belfry light seen through the openings.
    inst(uniq("TowerRoof"), D, "dg_floor_tile_large", 62, ty + 12.05, -86,
         scale=(1.9, 1.0, 1.9))
    inst(uniq("TowerRoof"), D, "dg_floor_tile_large", 62, ty + 12.29, -86,
         scale=(1.35, 1.0, 1.35))
    inst(uniq("TowerRoof"), D, "dg_floor_tile_large", 62, ty + 12.53, -86,
         scale=(0.75, 1.0, 0.75))
    inst(uniq("TowerBanner"), D, "dg_banner_patternA_red", 62, ty + 4.4, -83.4,
         yaw=math.pi)
    inst(uniq("TowerFire"), D, "bf", 62, ty + 9.2, -86, props=["flame_scale = 1.2"])
    body_box("TowerBody", D, 62, ty + 6.0, -86, 5.2, 12.5, 5.2)
    # Portal lanterns, graves, breakables.
    for x, z in ((69.5, -73.5), (69.5, -78.5)):
        inst(uniq("Torch"), D, "hw_lantern_standing", x, H(x, z) - 0.05, z)
        inst(uniq("TorchFire"), D, "bf", x, H(x, z) + 0.74, z,
             props=["flame_scale = 0.55"])
    # Lanterns flanking the belfry tower door.
    for x, z in ((59.3, -83.0), (64.7, -83.0)):
        inst(uniq("TowerLantern"), D, "hw_lantern_standing", x, H(x, z) - 0.05, z)
        inst(uniq("TowerLampFire"), D, "bf", x, H(x, z) + 0.74, z,
             props=["flame_scale = 0.55"])
    seat(uniq("Grave"), D, "hw_gravestone", 54, -79, yaw=0.8)
    seat(uniq("Grave"), D, "hw_grave_B", 55.5, -71.5, yaw=-0.4)
    seat(uniq("Grave"), D, "hw_gravemarker_A", 68, -69.5, yaw=1.9)
    for x, z, v in ((58, -82, 0), (66.5, -71, 1)):
        inst(uniq("Breakable"), P, "bp", x, H(x, z), z, props=[f"variant = {v}"])
    # Outer rim dressing: dead trees + rubble on the arena's cliff lip.
    seat(uniq("RimTree"), D, "hw_tree_dead_medium", 51.5, -83, yaw=0.6, scale=(1.2, 1.2, 1.2))
    seat(uniq("RimTree"), D, "hw_tree_dead_medium", 72.5, -69, yaw=2.8, scale=(1.05, 1.05, 1.05))
    seat(uniq("RimRock"), D, "dg_rubble_half", 50.5, -67.5, sink=0.7)
    inst("ChestSummit", P, "bc", 56.5, H(56.5, -81.5), -81.5)
    # Shrine3 was at (58.5,-70.5): H 1.29 on a 73 deg gorge wall —
    # the gorge carve eats the landing capsule's west edge there
    # (Kazuo: "i see the shrine in a wierd spot", 2026-12-01).
    # Moved onto the flat summit apron (H 9.81, slope ~0): the
    # pre-Warden checkpoint at the arena's south edge.
    inst("Shrine3", P, "sh", 62.5, H(62.5, -74.5), -74.5)
    # Enemies: none placed here; the Warden is a root node (stage contract).


# ---------------------------------------------------------------- main
def main():
    register_resources()
    infra_subs()
    node('[node name="Stage01Graveyard" type="Node3D"]', ['script = ExtResource("ss")'])
    infra_nodes()
    inst("Stage01V2Terrain", ".", "tv2")
    inst("Player", ".", "p", -38, H(-38, 20) + 0.2, 20, yaw=-0.88)
    inst("HUD", ".", "h")
    # Warden placement (moved 2026-12-02, Kazuo: stepping off
    # the bridge was "too close from the castle" — he stood
    # 1.2 m from Shrine3 and ~1 m past the S3 deck end with
    # his guard skeleton, so the landing was a point-blank
    # boss fight with no room to retreat or even save). He
    # now holds the arena's north-east, between the belfry
    # and the portal approach: 6.5 m from the portal (still
    # inside its 14 m seal), 5.8 m from Shrine3, ~6 m of open
    # apron between him and the deck landing.
    inst("Warden", ".", "wd", 65.5, H(65.5, -79.5) + 0.3, -79.5)
    inst("ExitPortal", ".", "ep", 71, H(71, -76), -76)
    zone1()
    zone2()
    zone3()
    zone4()
    zone5()
    zone6()
    zone7()
    # Gorge kill basin: falling off the gauntlet is a lethal splash-down.
    plain("HazardBasin", ".", "Area3D", 56, -2.0, -64, props=['script = ExtResource("hb")'])
    sid = box_shape_id(20, 2.5, 20)
    node('[node name="Collision" type="CollisionShape3D" parent="HazardBasin"]',
         [f'shape = SubResource("{sid}")'])
    # Assemble.
    load_steps = len(EXT) + len(SUBS)
    out = [f'[gd_scene load_steps={load_steps} format=3 uid="uid://grim_stage01_v2"]', ""]
    for eid, (etype, path) in EXT.items():
        out.append(f'[ext_resource type="{etype}" path="{path}" id="{eid}"]')
    out.append("")
    for body in SUBS.values():
        out.append(body)
        out.append("")
    out.extend(NODES)
    with open(OUT, "w") as f:
        f.write("\n\n".join(out) + "\n")
    print(f"WROTE {OUT}: {len(NODES)} node blocks, {len(EXT)} ext, {len(SUBS)} subs")


if __name__ == "__main__":
    main()
