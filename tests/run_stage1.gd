extends SceneTree
## Stage 1 (5-zone S-curve) integration: layout, roster, shrines, relics,
## hazards, and the Warden clear condition.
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
	check(validator.validate_level(layout.validator_checks(), cfg).is_empty(), "stage 1 layout passes jump validator (all 5 zones)")

	var stage: Node = load("res://src/world/stages/stage_01_graveyard.tscn").instantiate()
	root.add_child(stage)
	var p = stage.get_node("Player")
	p.input_locked_for_test = true
	for n in ["Skeleton1", "Skeleton2", "Spitter1", "Skeleton3", "Boneguard1", "Skeleton4", "Boneguard2",
			"Skeleton5", "Boneguard3", "Skeleton6", "Spitter2", "Warden",
			"Shrine1", "Shrine2", "Shrine3", "Grave4", "Grave6", "Pendulum", "Pendulum2",
			"Acid1", "Acid2", "Ledge2", "Moon", "Bell1", "Bell2", "SealedGate", "Chest1", "Chest2", "Chest3", "Chest4", "MovingPlatform1", "MovingPlatform2", "ExitPortal"]:
		check(stage.get_node_or_null(n) != null, "stage has " + n)
	check(layout.zone_enemy_counts() == [2, 6, 1, 4, 4, 4, 1], "zone enemy counts 2/6/1/4/4/4/1 (7 zones, ambush included)")
	for i in 40:
		await physics_frame
	check(p.is_on_floor(), "player lands at stage spawn")

	# Menu overlay must never block automated runs.
	var overlay = stage.get_node("MenuOverlay")
	check(not overlay.title_shown and not paused, "menu overlay skips automated runs (no title, no pause)")
	overlay.toggle_pause()
	check(paused and overlay.pause_shown, "pause menu toggles tree pause on")
	overlay.toggle_pause()
	check(not paused and not overlay.pause_shown, "pause menu resumes cleanly")
	check(get_nodes_in_group("enemies").size() == 18, "expanded roster: 18 placed enemies (10 skeletons, 4 boneguards, 3 spitters, warden)")
	check(stage.total_enemies == 22, "mastery total counts 18 placed + 4 ambush skeletons")
	var relics: int = 0
	for b in get_nodes_in_group("breakable"):
		if b.get("grants_armor_upgrade"):
			relics += 1
	check(relics == 2, "exactly 2 relic graves (zone 2 island + zone 4 alcove)")

	# Shrine 1: checkpoint + shield repair + gold banking + armor restore.
	p.shield_broken = true
	p.shield_durability = 0.0
	p.unbanked_gold = 50
	p.armor.tier = 1  # BOXERS going in: first discovery restores Silver
	p.global_position = stage.get_node("Shrine1").global_position + Vector3(0, 0.3, 0)
	for i in 10:
		await physics_frame
	check(p.armor.tier == 2, "shrine restores armor to Silver on first discovery")
	check(not p.shield_broken and p.shield_durability == p.cfg.shield_max_durability, "shrine repairs broken shield")
	check(p.banked_gold == 50 and p.unbanked_gold == 0, "shrine banks gold")
	check(p.checkpoint_position.distance_to(stage.get_node("Shrine1").global_position) < 3.5, "shrine sets checkpoint")
	p.armor.tier = 1
	stage.get_node("Shrine1")._on_body(p)
	check(p.armor.tier == 1, "shrine armor restore is one-time (re-touch does not farm armor)")

	# Zone 2 spitter snipes across the acid from its pillar.
	p.global_position = stage.get_node("Spitter1").global_position + Vector3(5, 0.5, 0)
	var saw_ball: bool = false
	for i in 220:
		await physics_frame
		if get_nodes_in_group("projectiles").size() > 0:
			saw_ball = true
			break
	check(saw_ball, "zone 2 grave spitter lobs projectile at player")

	# Crumbling ledge (zone 2 causeway) drops after being stood on, then reforms.
	var ledge = stage.get_node("Ledge2")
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
	p.global_position = Vector3(8, -1.0, -14)
	p.velocity = Vector3.ZERO
	for i in 15:
		await physics_frame
	check(p.armor.tier == tier_before - 1 or p.global_position.distance_to(p.checkpoint_position) < 2.0, "acid damages and resets to checkpoint")

	# Relic grave #1 (zone 2 island): shattering it upgrades Silver -> Gold.
	var grave4 = stage.get_node("Grave4")
	check(grave4.grants_armor_upgrade and not stage.get_node("Grave3").grants_armor_upgrade, "relic graves marked (island yes, courtyard no)")
	p.armor.tier = 2  # SILVER
	p.spirits = 0
	grave4.take_hit(999, p.global_position)
	check(p.armor.tier == 3, "relic grave upgrades silver -> gold")

	# Moving platform (zone 4 trench ferry) oscillates on its sine.
	var mp1 = stage.get_node("MovingPlatform1")
	var mp_x0: float = mp1.global_position.x
	for i in 40:
		await physics_frame
	check(absf(mp1.global_position.x - mp_x0) > 0.2, "moving platform travels over physics ticks")

	# Sealed gate + bells: plunge bell ignores melee; boomerang snipes bell 1.
	var gate = stage.get_node("SealedGate")
	var bell1 = stage.get_node("Bell1")
	var bell2 = stage.get_node("Bell2")
	check(not gate.unlocked, "sealed gate starts locked")
	check(bell2.take_hit(10, p.global_position, {"plunge": false}) == false and not bell2.has_rung, "plunge bell ignores melee hits")
	p.global_position = Vector3(13, 3.05, -40.8)
	p.velocity = Vector3.ZERO
	p.throw_charges = 2.0
	var bd: Vector3 = bell1.global_position - p.global_position
	p.get_node("BodyPivot").rotation.y = atan2(-bd.x, -bd.z)
	p.try_throw_shield()
	var sniped: bool = false
	for i in 90:
		await physics_frame
		if bell1.has_rung:
			sniped = true
			break
	check(sniped, "shield boomerang snipes bell 1 from terrace 2")
	check(not gate.unlocked, "gate stays sealed after 1 of 2 bells")
	check(bell2.take_hit(20, p.global_position, {"plunge": true}) and bell2.has_rung, "plunge rings bell 2")
	check(gate.unlocked and gate.get_node("Collision").disabled, "gate unlocks + drops collision after both bells")
	for i in 200:
		await physics_frame
	check(gate.is_open() and gate.global_position.y > gate.start_y + 3.9, "gate slides up 4 m once unlocked")

	# Buried chest 1: plunge-only, pays gold + spirits, counts as a secret.
	var chest1 = stage.get_node("Chest1")
	var gold0: int = p.unbanked_gold
	var spirits0: int = p.spirits
	check(chest1.take_hit(10, p.global_position, {"plunge": false}) == false and not chest1.opened, "buried chest ignores melee hits")
	check(chest1.take_hit(20, p.global_position, {"plunge": true}) and chest1.opened, "buried chest opens on plunge")
	check(p.unbanked_gold == gold0 + 30, "buried chest awards +30 gold")
	check(p.spirits == spirits0 + 12, "buried chest awards +12 spirits")
	check(stage.secrets_found == 1 and stage.total_secrets == 7, "secret_found counted (1 of 7 chests)")

	# Exploration depth: High Road catwalk + cache, sunken undercroft.
	check(stage.get_node_or_null("CatwalkHR") != null, "zone 3 high road catwalk exists")
	check(stage.get_node_or_null("GraveHighRoad") != null, "high road carries a bonus gold cache")
	check(stage.get_node("Chest3").global_position.y < 0.0, "buried chest 3 relocated to the sunken undercroft")
	check(stage.get_node_or_null("MeadowFloor") != null, "zone 1B rolling meadow exists")
	var ceil_c = stage.get_node_or_null("CatacombCeiling")
	check(ceil_c != null and ceil_c.use_collision, "zone 3B catacombs are roofed (collision ceiling blocks the sky)")
	check(stage.get_node_or_null("Chest5") != null and stage.get_node_or_null("Chest6") != null and stage.get_node_or_null("Chest7") != null, "buried chests 5-7 placed (meadow alcove, catacomb pillar, side vault)")

	# Ambush grave: proximity springs a live skeleton that feeds the
	# Mastery kill counter.
	var kills0: int = stage.kills
	var amb = stage.get_node("AmbushGraveM1")
	p.global_position = amb.global_position + Vector3(0, 0.4, 3.5)
	p.velocity = Vector3.ZERO
	var sprung: bool = false
	for i in 90:
		await physics_frame
		if amb.sprung:
			sprung = true
			break
	check(sprung and is_instance_valid(amb.enemy), "ambush grave springs a live crypt skeleton on proximity")
	check(get_nodes_in_group("enemies").size() == 19, "ambush skeleton joins the enemies group (18 + 1)")
	amb.enemy.take_hit(999, p.global_position)
	await physics_frame
	check(stage.kills == kills0 + 1, "ambush kill feeds the mastery kill counter")

	# Warden at the summit: slam shockwave + exposed recovery + clear.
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
	var hud = stage.get_node("HUD")
	check(hud.boss_panel.visible and int(hud.boss_bar.value) == warden.hp, "boss bar tracks warden hp")
	warden.take_hit(999, warden.global_position + Vector3(1, 0, 0))
	await physics_frame
	await physics_frame
	check(not hud.boss_panel.visible, "boss bar hides on boss death")
	await physics_frame
	check(stage.cleared, "warden death clears the stage")
	var portal = stage.get_node("ExitPortal")
	check(portal.active, "warden death activates the exit portal (gatekeeper)")
	check(not stage.scorecard_shown, "scorecard waits for portal entry")
	p.global_position = portal.global_position + Vector3(0, 0.3, 0)
	p.velocity = Vector3.ZERO
	for i in 40:
		await physics_frame
		if stage.scorecard_shown:
			break
	check(stage.scorecard_shown and stage.scorecard.visible, "portal entry shows the mastery scorecard")
	check(stage.title_label.text.contains("RANK"), "scorecard title carries the rank")
	check(stage.enemies_label.text.begins_with("ENEMIES:"), "scorecard lists enemies")
	check(stage.secrets_label.text == "SECRETS: 1/7", "scorecard lists secrets found")
	check(stage.gold_label.text.begins_with("GOLD BANKED:"), "scorecard lists gold")
	check(stage.time_label.text.begins_with("TIME:"), "scorecard lists time")

	print("---")
	print(total, " checks, ", failures, " failures")
	if failures == 0:
		print("STAGE1 PASSED")
		quit(0)
	else:
		print("STAGE1 FAILED")
		quit(1)
