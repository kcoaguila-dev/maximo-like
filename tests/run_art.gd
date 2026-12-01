extends SceneTree
## Phase 3 checks: armor mesh toggling, kit prefabs load, grave breaks.
## godot --headless --path . --script res://tests/run_art.gd

var failures: int = 0
var total: int = 0

func check(cond: bool, name: String) -> void:
	total += 1
	if cond:
		print("PASS ", name)
	else:
		failures += 1
		print("FAIL ", name)

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	# Playerless HUD (regression): hud.tscn readied in a scene
	# with NO "player" group member must not error or loop —
	# _ready defers ONE retry and _wire_player returns silently
	# (the CombatVfx pattern). The old _wire_player re-deferred
	# itself every idle frame forever in such a scene. Runs
	# before the gym loads so the group is genuinely empty.
	var lone_branch := Node.new()
	root.add_child(lone_branch)
	var lone_hud: Node = load("res://src/ui/hud.tscn").instantiate()
	lone_branch.add_child(lone_hud)
	for i in 3:
		await process_frame
	check(is_instance_valid(lone_hud) and lone_hud.player == null, "playerless hud.tscn readies cleanly and stays unwired across frames")
	lone_branch.queue_free()
	await process_frame
	for path in ["res://src/world/prefabs/gravestone.tscn", "res://src/world/prefabs/dead_tree.tscn", "res://src/world/prefabs/iron_fence.tscn", "res://src/world/prefabs/stone_pillar.tscn", "res://src/world/prefabs/gold_grave.tscn", "res://src/world/prefabs/breakable_prop.tscn"]:
		var ps0: PackedScene = load(path)
		check(ps0 != null and ps0.instantiate() != null, "prefab loads: " + path.get_file())
	# Five biome materials: distinct textures, distinct centre pixels.
	var biome_mats: Array = [Ps2Materials.grass_earth_material(), Ps2Materials.cobble_path_material(), Ps2Materials.cliff_rock_material(), Ps2Materials.crypt_brick_material(), Ps2Materials.timber_material()]
	var centres: Array = []
	var distinct: bool = true
	for bm in biome_mats:
		var px: Color = bm.albedo_texture.get_image().get_pixel(64, 64)
		if centres.has(px):
			distinct = false
		centres.append(px)
	check(distinct, "Ps2Materials: 5 biome materials are visually distinct")
	# Soft seams: mortar/gap pixels sit close to stone luminance (no grid).
	var cob_img: Image = Ps2Textures.cobble_image()
	var cob_diff: float = absf(cob_img.get_pixel(0, 16).get_luminance() - cob_img.get_pixel(16, 16).get_luminance())
	check(cob_diff < 0.18, "cobble seams are soft low-contrast shadows, not a black dev grid")
	var brk_img: Image = Ps2Textures.brick_image()
	var brk_diff: float = absf(brk_img.get_pixel(0, 8).get_luminance() - brk_img.get_pixel(20, 8).get_luminance())
	check(brk_diff < 0.18, "brick mortar is a soft seam, not a black dev grid")
	# Gold grave: no towering debug beacon — a flat rune ring instead.
	var grave_scene: Node = load("res://src/world/prefabs/gold_grave.tscn").instantiate()
	check(grave_scene.get_node_or_null("Beacon") == null and grave_scene.get_node_or_null("RuneRing") != null, "gold grave beacon replaced by a low ground rune ring")
	var tall_found: bool = false
	for ch in grave_scene.get_children():
		if ch is MeshInstance3D and ch.mesh is CylinderMesh and (ch.mesh as CylinderMesh).height > 1.2:
			tall_found = true
	check(not tall_found, "gold grave has no translucent cylinder taller than 1.2 m")
	grave_scene.free()
	# Enemy rigs must face the way they move: KayKit character
	# GLBs face +Z natively, so each enemy's Visual instance
	# carries a 180-degree flip aligning the mesh with the
	# root's logical forward. Without it, they moonwalk.
	for ep in ["crypt_skeleton", "shielded_boneguard", "grave_spitter", "bell_tower_warden"]:
		var en: Node = load("res://src/entities/enemies/" + ep + ".tscn").instantiate()
		var ev: Node3D = en.get_node("Visual")
		check(ev.transform.basis.z.normalized().dot(Vector3.FORWARD) > 0.99, "enemy visual faces its logical forward: " + ep)
		en.free()
	# Dead tree: tapered cylinder trunk (top thinner than base).
	var tree_scene: Node = load("res://src/world/prefabs/dead_tree.tscn").instantiate()
	var trunk_mesh = tree_scene.get_node("Trunk").mesh
	check(trunk_mesh is CylinderMesh and trunk_mesh.top_radius < trunk_mesh.bottom_radius, "dead tree trunk is a tapered twisted cylinder, not a box")
	tree_scene.free()
	var gym: Node = load("res://src/world/stages/greybox_gym.tscn").instantiate()
	root.add_child(gym)
	var p = gym.get_node("Player")
	p.input_locked_for_test = true
	for i in 30:
		await physics_frame
	var vis: Node3D = p.get_node("BodyPivot/Visual")
	check(vis.get_node("SilverSet").visible and not vis.get_node("GoldSet").visible and not vis.get_node("BoxersSet").visible, "silver set visible at start")
	p.armor.tier = 3  # GOLD
	p._refresh_visual()
	check(vis.get_node("GoldSet").visible and not vis.get_node("SilverSet").visible, "gold set toggles on")
	p.armor.tier = 1  # BOXERS
	p._refresh_visual()
	check(vis.get_node("BoxersSet").visible and not vis.get_node("GoldSet").visible, "boxers set toggles on")
	p.shield_broken = true
	p._refresh_visual()
	check(not vis.get_node("ShieldMesh").visible, "shield mesh hides when broken")
	p.shield_broken = false
	# --- Phase A: hero one-shot animations are wired from spawn,
	# not gated behind the Flameblade drop (they lived inside
	# _ignite_sword and never connected without the relic). ---
	var ha = p.get_node("HeroAnim")
	check(p.relics == null or not p.relics.has("flameblade"), "art gym player starts without flameblade")
	p.spin_slash_performed.emit(p.global_position)
	check(ha.forced == "2H_Melee_Attack_Spin", "spin slash one-shot plays without flameblade")
	p.shield_thrown.emit()
	check(ha.forced == "Throw", "shield throw one-shot plays without flameblade")
	p.parry_landed.emit(p.global_position)
	check(ha.forced == "Block_Attack", "parry one-shot plays without flameblade")
	# --- Phase A: armor tier changes keep the Fresnel rim and
	# re-apply relic tints the fresh tier material would erase. ---
	p.grant_relic("quake_plunge")
	p.armor.tier = 3  # GOLD
	p.armor_changed.emit(3, p.armor.hp(p.cfg))
	var leg = vis.find_child("Knight_LegLeft", true, false)
	var leg_mat = leg.material_override as StandardMaterial3D
	check(leg_mat != null and leg_mat.next_pass != null, "tier change preserves the Fresnel rim next_pass")
	check(leg_mat.emission_enabled and leg_mat.emission.is_equal_approx(Color(0.9, 0.58, 0.14)), "quake leg glow re-applied after tier change")
	# --- Phase A: storm tint lands on the VISIBLE ShieldMesh,
	# not the hidden KayKit shields. ---
	p.grant_relic("storm_boomerang")
	var shield_mi: MeshInstance3D = null
	for n in vis.get_node("ShieldMesh").find_children("", "MeshInstance3D", true, false):
		shield_mi = n
		break
	check(shield_mi != null and (shield_mi.material_override as StandardMaterial3D) != null and (shield_mi.material_override as StandardMaterial3D).emission_enabled, "storm boomerang tints the visible ShieldMesh")
	# Breakable grave: two sword hits (10+10) shatter the 20 HP gravestone.
	var grave = gym.get_node("Gravestone")
	var spirits_before: int = p.spirits
	check(grave.take_hit(10, p.global_position) == false and grave.hp == 10, "grave cracks on first hit")
	check(grave.take_hit(10, p.global_position) == true, "grave shatters on second hit")
	await physics_frame
	check(p.spirits > spirits_before, "shattered grave pays spirits")
	# --- HUD art (2026-12-01 audit): every earnable relic has a
	# badge glyph (glass_ember rendered an empty plaque), and the
	# shield bar's throw notches derive from the tuning fraction
	# hud.gd pushes in, not hardcoded thirds ---
	var hud_art: Control = load("res://src/ui/hud_art.gd").new()
	root.add_child(hud_art)
	for rid in [RelicState.FLAMEBLADE, RelicState.STORM_BOOMERANG, RelicState.QUAKE_PLUNGE, RelicState.GLASS_EMBER]:
		check(hud_art.GLYPH_RELICS.has(rid), "relic badge glyph exists: " + rid)
	hud_art.relics = [RelicState.GLASS_EMBER]
	hud_art.queue_redraw()
	await process_frame
	await process_frame
	check(hud_art.is_inside_tree(), "hud art survives a redraw with the glass_ember badge")
	hud_art.shield_throw_frac = 0.25
	check(hud_art.shield_notch_fracs() == [0.25, 0.5, 0.75], "shield notches at multiples of shield_throw_frac (0.25)")
	hud_art.shield_throw_frac = 1.0 / 3.0
	check(hud_art.shield_notch_fracs() == [1.0 / 3.0, 2.0 / 3.0], "shield notches at multiples of shield_throw_frac (1/3)")
	hud_art.shield_throw_frac = 0.5
	check(hud_art.shield_notch_fracs() == [0.5], "shield notches at multiples of shield_throw_frac (0.5)")
	hud_art.free()
	print("---")
	print(total, " checks, ", failures, " failures")
	if failures == 0:
		print("ART PASSED")
		quit(0)
	else:
		print("ART FAILED")
		quit(1)
