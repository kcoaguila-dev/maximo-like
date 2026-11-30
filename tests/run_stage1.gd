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
	check(layout.zone_enemy_counts() == [2, 9, 2, 5, 8, 5, 3], "zone enemy counts 2/9/2/5/8/5/3 (7 zones, ambush + lockdown + crows included)")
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
	check(get_nodes_in_group("enemies").size() == 24, "expanded roster: 24 placed enemies (10 skeletons, 4 boneguards, 3 spitters, warden, 6 crows)")
	check(stage.total_enemies == 34, "mastery total counts 24 placed + 6 ambush skeletons + 4 lockdown waves")
	var relics: int = 0
	for b in get_nodes_in_group("breakable"):
		if b.get("grants_armor_upgrade"):
			relics += 1
	check(relics == 3, "exactly 3 relic graves (zone 2 island + zone 4 alcove + catacomb nook)")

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
	p.invuln_left = 99.0  # a crow guards this spitter now; observe, don't die
	var saw_ball: bool = false
	for i in 220:
		await physics_frame
		if get_nodes_in_group("projectiles").size() > 0:
			saw_ball = true
			break
	check(saw_ball, "zone 2 grave spitter lobs projectile at player")
	p.invuln_left = 0.0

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
	p.global_position = Vector3(13, 3.6, -40.8)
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
	check(stage.secrets_found == 1 and stage.total_secrets == 9, "secret_found counted (1 of 9 chests)")

	# Exploration depth: High Road catwalk + cache, sunken undercroft.
	check(stage.get_node_or_null("CatwalkBridge1") != null and stage.get_node_or_null("CatwalkBody") != null, "zone 3 high road catwalk exists (kit bridges + collision deck)")
	check(stage.get_node_or_null("GraveHighRoad") != null, "high road carries a bonus gold cache")
	check(stage.get_node("Chest3").global_position.y < 0.0, "buried chest 3 relocated to the sunken undercroft")
	check(stage.get_node_or_null("Stage01Terrain") != null and stage.get_node_or_null("BoulderM1") != null, "zone 1B rolling meadow exists (Blender terrain + climbable boulders)")
	var ceil_c = stage.get_node_or_null("CatacombCeiling")
	check(ceil_c != null and ceil_c.use_collision, "zone 3B catacombs are roofed (collision ceiling blocks the sky)")
	check(stage.get_node_or_null("Chest5") != null and stage.get_node_or_null("Chest6") != null and stage.get_node_or_null("Chest7") != null, "buried chests 5-7 placed (meadow alcove, catacomb pillar, side vault)")

	# Ambush grave: proximity springs a live skeleton that feeds the
	# Mastery kill counter.
	var kills0: int = stage.kills
	var amb = stage.get_node("AmbushGraveM1")
	var foes0: int = get_nodes_in_group("enemies").size()
	p.global_position = amb.global_position + Vector3(0, 0.4, 3.5)
	p.velocity = Vector3.ZERO
	var sprung: bool = false
	for i in 90:
		await physics_frame
		if amb.sprung:
			sprung = true
			break
	check(sprung and is_instance_valid(amb.enemy), "ambush grave springs a live crypt skeleton on proximity")
	check(get_nodes_in_group("enemies").size() == foes0 + 1, "ambush skeleton joins the enemies group (+1)")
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
	check(warden.show_boss_bar == false, "Stage 1 warden is an elite gatekeeper (show_boss_bar = false)")
	check(not hud.boss_panel.visible, "boss bar stays hidden in Stage 1 — diegetic tells instead")
	check(warden._wounded, "warden shows diegetic wound darkening below 50% hp")
	warden.take_hit(999, warden.global_position + Vector3(1, 0, 0))
	await physics_frame
	await physics_frame
	check(not hud.boss_panel.visible, "boss bar still hidden after the gatekeeper falls")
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
	check(stage.secrets_label.text == "SECRETS: 1/9", "scorecard lists secrets found")
	check(stage.gold_label.text.begins_with("GOLD BANKED:"), "scorecard lists gold")
	check(stage.time_label.text.begins_with("TIME:"), "scorecard lists time")

	# Acid environmental kill: a skeleton in the pool melts instantly and
	# the kill is credited to the player.
	var kills_acid: int = stage.kills
	var skel_acid = stage.get_node("Skeleton1")
	var acid1 = stage.get_node("Acid1")
	skel_acid.global_position = acid1.global_position + Vector3(0, 0.6, 0)
	skel_acid.velocity = Vector3.ZERO
	var melted: bool = false
	for i in 30:
		await physics_frame
		if not is_instance_valid(skel_acid) or skel_acid.dead:
			melted = true
			break
	check(melted, "a skeleton entering acid dies immediately (environmental kill)")
	check(stage.kills == kills_acid + 1, "acid kill feeds the mastery kill counter")

	# Secret wall: light hits thud off, heavy force shatters it open.
	var wall = stage.get_node("SecretWall1")
	p.global_position = Vector3(39, 6.05, -72)
	p.velocity = Vector3.ZERO
	await physics_frame
	wall.take_hit(10, p.global_position, {})
	check(not wall.broken, "secret wall ignores a light sword hit")
	wall.take_hit(10, p.global_position, {"heavy": true})
	check(wall.broken, "secret wall shatters under a heavy hit (relic nook opens)")

	# Catacomb lockdown: bars drop on entry, two waves, bars rise on clear.
	var lk = stage.get_node("AmbushLockdown")
	var kills_lk: int = stage.kills
	p.invuln_left = 99.0
	p.global_position = Vector3(30, 6.05, -72)
	p.velocity = Vector3.ZERO
	var lk_on: bool = false
	for i in 40:
		await physics_frame
		if lk.triggered and lk.bars_down:
			lk_on = true
			break
	check(lk_on, "stepping into the catacomb heart drops the lockdown bars")
	check(lk.wave_enemies.size() == 2, "lockdown wave 1: 2 skeletons")
	for e in lk.wave_enemies.duplicate():
		e.take_hit(999, e.global_position + Vector3(1, 0, 0))
	var wave2: bool = false
	for i in 60:
		await physics_frame
		if lk._wave == 2 and lk.wave_enemies.size() == 2:
			wave2 = true
			break
	check(wave2, "lockdown wave 2: boneguard + spitter")
	for e in lk.wave_enemies.duplicate():
		e.take_hit(999, e.global_position + Vector3(1, 0, 0))
	var lk_clear: bool = false
	for i in 40:
		await physics_frame
		if lk.cleared and not lk.bars_down:
			lk_clear = true
			break
	check(lk_clear, "clearing both waves raises the bars with a chime")
	check(stage.kills == kills_lk + 4, "lockdown wave kills feed the mastery counter")
	p.invuln_left = 0.0

	# Trap floor: stand on the meadow slab and it drops you into the room.
	var trap = stage.get_node("TrapFloor1")
	p.global_position = Vector3(31, 1.35, -11)
	p.velocity = Vector3.ZERO
	p.invuln_left = 99.0
	var trap_dropped: bool = false
	for i in 200:
		await physics_frame
		if not is_instance_valid(trap) and p.global_position.y < -1.0:
			trap_dropped = true
			break
	check(trap_dropped, "trap floor drops the player 3 m into the sunken ambush room")
	p.global_position = Vector3(31, 1.5, -4)
	p.velocity = Vector3.ZERO
	p.invuln_left = 0.0

	# World seam + fall safety net (hands-on play run findings).
	p.global_position = Vector3(14, 2.0, -6)
	p.velocity = Vector3.ZERO
	var seam_landed: bool = false
	for i in 60:
		await physics_frame
		if p.is_on_floor():
			seam_landed = true
			break
	check(seam_landed and absf(p.global_position.y) < 0.6, "courtyard NE seam is floored (no hole at x 12..16, z -7..8)")
	var deaths_fall: int = stage.deaths
	p.global_position = Vector3(0, -30, 0)
	p.velocity = Vector3.ZERO
	var rescued: bool = false
	for i in 30:
		await physics_frame
		if p.global_position.y > -2.0:
			rescued = true
			break
	check(rescued and stage.deaths == deaths_fall + 1, "falling out of the world is a death + checkpoint respawn, never an endless fall")

	# World boundaries: blockers, dry undercroft, unjumpable vista fence,
	# and a basin death that still drops a reclaimable grave.
	var basin = stage.get_node("HazardBasin")
	var uc = stage.get_node("UndercroftFloor")
	var uc_top: float = uc.position.y + uc.size.y * 0.5
	check(basin != null and uc_top > basin.global_position.y + 1.0, "Sunken Undercroft floor stays safely above the swamp basin")
	check(stage.get_node_or_null("PerimeterBlockers") != null and stage.get_node("PerimeterBlockers").is_in_group("perimeter_wall") and stage.get_node("PerimeterBlockers").get_child_count() >= 8, "perimeter blocker ring seals the valley rims (terrain body is in perimeter_wall too)")
	var deaths_fence: int = stage.deaths
	p.global_position = Vector3(31, 2.8, 4.0)
	p.velocity = Vector3.ZERO
	for i in 10:
		await physics_frame
	p.set_move(Vector2(0, 1))
	p.do_jump_press()
	var max_z: float = p.global_position.z
	var dj_done: bool = false
	for i in 200:
		await physics_frame
		max_z = maxf(max_z, p.global_position.z)
		if not dj_done and p.jumps_used == 1 and p.velocity.y < 0.5:
			p.do_jump_press()
			dj_done = true
		if i > 40 and dj_done and p.is_on_floor():
			break
	p.set_move(Vector2.ZERO)
	check(max_z > 5.5 and p.is_on_floor() and p.global_position.z < 7.2 and stage.deaths == deaths_fence, "vista fence + blocker keep a jumping player inside the meadow")
	p.global_position = Vector3(0, 0.3, 0)
	p.velocity = Vector3.ZERO
	for i in 15:
		await physics_frame
	var safe_pos: Vector3 = p.last_safe_ground_pos
	p.unbanked_gold = 40
	var graves_before: Array = get_nodes_in_group("gold_grave")
	var deaths_basin: int = stage.deaths
	p.global_position = Vector3(23, 0.5, 14)
	p.velocity = Vector3.ZERO
	var basin_died: bool = false
	for i in 90:
		await physics_frame
		if stage.deaths == deaths_basin + 1:
			basin_died = true
			break
	var grave = null
	for g in get_nodes_in_group("gold_grave"):
		if not graves_before.has(g) and g.amount > 0:
			grave = g
	check(basin_died and grave != null and grave.global_position.y > -2.6 and grave.global_position.distance_to(safe_pos) < 1.6, "basin death drops the gold grave on the last safe ground (reclaimable)")

	# V2 rebuild: Blender terrain + prop kit, biome vertex colors.
	var env_res = stage.get_node("WorldEnvironment").environment
	check(env_res.fog_enabled and env_res.fog_height_density > 0.0, "moonlit depth fog + valley height mist enabled")
	var terrain_mi = stage.get_node("Stage01Terrain/TerrainGlb/Stage01Terrain") as MeshInstance3D
	var t_arrays: Array = terrain_mi.mesh.surface_get_arrays(0)
	var t_colors: PackedColorArray = t_arrays[Mesh.ARRAY_COLOR]
	var palette := {}
	for c in t_colors:
		palette[Vector3(snappedf(c.r, 0.02), snappedf(c.g, 0.02), snappedf(c.b, 0.02))] = true
	check(t_colors.size() > 1000 and palette.size() >= 4, "terrain carries the storybook vertex-color palette (grass/dirt/cobble/cliff/bog)")
	var t_aabb: AABB = terrain_mi.mesh.get_aabb()
	check(t_aabb.size.y > 18.0 and t_aabb.position.y < -3.0, "terrain spans valley floor to cliff rim (sealed bowl, no floating platforms)")
	var m_cobble = stage.get_node("StoneZ2A").material
	var m_crypt = stage.get_node("CatacombFloor").material
	check(m_cobble != null and m_crypt != null and m_cobble != m_crypt, "kept stonework still routes Ps2Materials (cobble causeway vs crypt catacombs)")
	check(stage.get_node_or_null("BoulderM2") != null and stage.get_node_or_null("BoulderM3") != null, "three climbable mossy boulders in the meadow bowl (M1 checked earlier)")
	var basin_mat = stage.get_node("BasinSurface").get_surface_override_material(0)
	check(basin_mat is StandardMaterial3D and not basin_mat.emission_enabled and basin_mat.roughness >= 0.99, "basin is a dark non-emissive murky valley floor (no acid shader)")
	check(stage.get_node_or_null("Mausoleum1") != null and stage.get_node_or_null("Belfry1") != null and stage.get_node_or_null("ArchMouth") != null, "kit landmarks placed (courtyard mausoleum, summit belfry, catacomb arch)")
	check(stage.get_node_or_null("Springboard1") != null and stage.get_node_or_null("BranchCache") != null and stage.get_node_or_null("ChestPocket") != null, "micro-beats placed (springboard, acid-branch cache, starter-pocket chest)")
	var prop_count: int = 0
	for c in stage.get_children():
		if c is BreakableProp:
			prop_count += 1
	check(prop_count == 13, "stage populated with 13 breakable props (12 sandbox + acid-branch cache)")
	var orbs0: int = 0
	for c in stage.get_children():
		if c is LootOrb:
			orbs0 += 1
	var prop1 = stage.get_node("PropCourtyardCrate1")
	var gold_prop0: int = p.unbanked_gold
	check(prop1.take_hit(10, p.global_position) and prop1.broken, "breakable prop shatters on a single sword hit")
	check(p.unbanked_gold == gold_prop0 + p.cfg.breakable_gold_value, "breakable prop pays its gold value")
	var orbs1: int = 0
	for c in stage.get_children():
		if c is LootOrb:
			orbs1 += 1
	check(orbs1 - orbs0 == p.cfg.breakable_gold_orbs + p.cfg.breakable_spirit_orbs, "breakable prop bursts a physical loot-orb fountain")
	for i in 150:
		await physics_frame
	var orbs2: int = 0
	for c in stage.get_children():
		if c is LootOrb:
			orbs2 += 1
	var chest2 = stage.get_node("Chest2")
	check(chest2.take_hit(20, p.global_position, {"plunge": true}) and chest2.opened, "buried chest 2 opens on plunge (fountain test)")
	var orbs3: int = 0
	for c in stage.get_children():
		if c is LootOrb:
			orbs3 += 1
	check(orbs3 - orbs2 == p.cfg.chest_gold_orbs + p.cfg.chest_spirit_orbs, "buried chest spawns a physical loot-orb fountain on plunge")

	print("---")
	print(total, " checks, ", failures, " failures")
	if failures == 0:
		print("STAGE1 PASSED")
		quit(0)
	else:
		print("STAGE1 FAILED")
		quit(1)
