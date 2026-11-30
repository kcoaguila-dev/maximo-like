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
	# Breakable grave: two sword hits (10+10) shatter the 20 HP gravestone.
	var grave = gym.get_node("Gravestone")
	var spirits_before: int = p.spirits
	check(grave.take_hit(10, p.global_position) == false and grave.hp == 10, "grave cracks on first hit")
	check(grave.take_hit(10, p.global_position) == true, "grave shatters on second hit")
	await physics_frame
	check(p.spirits > spirits_before, "shattered grave pays spirits")
	print("---")
	print(total, " checks, ", failures, " failures")
	if failures == 0:
		print("ART PASSED")
		quit(0)
	else:
		print("ART FAILED")
		quit(1)
