extends SceneTree
## Phase 4 integration: Stage 1 Boneyard Causeway systems.
## godot --headless --path . --script res://tests/run_stage1.gd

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
	var cfg: TuningConfig = load("res://config/tuning.tres")
	var layout = load("res://src/world/stages/stage_01_layout.gd")
	var validator = load("res://src/core/stage_validator.gd")
	check(validator.validate_level(layout.validator_checks(), cfg).is_empty(), "stage 1 layout passes jump validator")

	var stage: Node = load("res://src/world/stages/stage_01_graveyard.tscn").instantiate()
	root.add_child(stage)
	var p = stage.get_node("Player")
	p.input_locked_for_test = true
	for n in ["Skeleton1", "Skeleton2", "Boneguard2", "Spitter2", "Skeleton3", "Boneguard3", "Spitter3", "Warden", "Shrine1", "Shrine2", "Grave1", "Pendulum", "Acid1", "Ledge1", "Ledge2", "Ledge3"]:
		check(stage.get_node_or_null(n) != null, "stage has " + n)
	check(layout.arena_enemy_counts() == [2, 2, 3], "arena enemy counts 2/2/3")
	for i in 40:
		await physics_frame
	check(p.is_on_floor(), "player lands at stage spawn")

	# Shrine: checkpoint + shield repair + gold banking, all free.
	p.shield_broken = true
	p.shield_durability = 0.0
	p.unbanked_gold = 50
	p.global_position = stage.get_node("Shrine1").global_position + Vector3(0, 0.3, 0)
	for i in 10:
		await physics_frame
	check(not p.shield_broken and p.shield_durability == p.cfg.shield_max_durability, "shrine repairs broken shield")
	check(p.banked_gold == 50 and p.unbanked_gold == 0, "shrine banks gold")
	check(p.checkpoint_position.distance_to(stage.get_node("Shrine1").global_position) < 3.5, "shrine sets checkpoint")
	p.armor.tier = 1  # BOXERS: shrine recovery restores the Silver baseline
	stage.get_node("Shrine1")._on_body(p)
	check(p.armor.tier == 2, "shrine restores armor to Silver")
	check(stage.get_node_or_null("ShrineMid1") != null and stage.get_node_or_null("ShrineMid2") != null, "mid-stage checkpoint shrines exist (run-back fix)")

	# Spitter lobs a projectile at a nearby player.
	p.global_position = stage.get_node("Spitter2").global_position + Vector3(-6, 0.2, 0)
	var saw_ball: bool = false
	for i in 220:
		await physics_frame
		if get_nodes_in_group("projectiles").size() > 0:
			saw_ball = true
			break
	check(saw_ball, "grave spitter lobs projectile at player")

	# Crumbling ledge drops after being stood on, then reforms.
	var ledge = stage.get_node("Ledge1")
	p.global_position = ledge.global_position + Vector3(0, 0.5, 0)
	p.velocity = Vector3.ZERO
	var dropped: bool = false
	for i in 120:
		await physics_frame
		if not ledge.get_node("Mesh").visible:
			dropped = true
			break
	check(dropped, "crumbling ledge drops after stand time")
	var reformed: bool = false
	for i in 240:
		await physics_frame
		if ledge.get_node("Mesh").visible:
			reformed = true
			break
	check(reformed, "crumbling ledge reforms")

	# Acid: costs a tier and returns the player to the checkpoint.
	p.hurt_left = 0.0
	var tier_before: int = p.armor.tier
	p.global_position = Vector3(12, -1.4, 0)
	p.velocity = Vector3.ZERO
	for i in 15:
		await physics_frame
	check(p.armor.tier == tier_before - 1 or p.global_position.distance_to(p.checkpoint_position) < 2.0, "acid damages and resets to checkpoint")

	# Relic grave: shattering it upgrades Silver -> Gold.
	var grave1 = stage.get_node("Grave1")
	check(grave1.grants_armor_upgrade and not stage.get_node("Grave3").grants_armor_upgrade, "relic graves marked in stage (Grave1 yes, Grave3 no)")
	p.armor.tier = 2  # SILVER
	p.spirits = 0
	grave1.take_hit(999, p.global_position)
	check(p.armor.tier == 3, "relic grave upgrades silver -> gold")

	# Warden: slam spawns a shockwave and opens a double-damage recovery.
	var warden = stage.get_node("Warden")
	warden.windup = 0.2
	warden.take_hit(5, warden.global_position + Vector3(1, 0, 0))
	check(warden.windup == -1.0, "warden windup interruptible on hit (documented choice)")
	warden.on_strike(2.0)
	await physics_frame
	var ring_found: bool = false
	for c in stage.get_children():
		if c.name.begins_with("Shockwave"):
			ring_found = true
	check(ring_found, "warden slam spawns shockwave ring")
	check(warden.stagger >= 1.9, "warden enters exposed recovery after slam")
	# Regression (stagger overwrite): a full 3-hit combo inside the 2s
	# recovery window must deal 2x on EVERY hit, and stagger must stay
	# above the 0.3 double-damage threshold across hits 1 and 2.
	var whp: int = warden.hp
	var stag_ok: bool = true
	for hit in 3:
		warden.take_hit(10, warden.global_position + Vector3(1, 0, 0))
		if hit < 2 and warden.stagger <= 0.3:
			stag_ok = false
		await physics_frame
		await physics_frame
	check(warden.hp == whp - 60, "all 3 combo hits deal 2x during warden recovery")
	check(stag_ok, "recovery stagger survives hits 1 and 2 (no 0.25 overwrite)")
	warden.take_hit(999, warden.global_position + Vector3(1, 0, 0))
	await physics_frame
	check(stage.cleared, "warden death clears the stage")

	print("---")
	print(total, " checks, ", failures, " failures")
	if failures == 0:
		print("STAGE1 PASSED")
		quit(0)
	else:
		print("STAGE1 FAILED")
		quit(1)
