extends SceneTree
## Stage 1 v2 (7-zone organic S-curve, KayKit build) behavioral contracts:
## layout reachability, zone roster, floors/roof, shrines, bells + sealed
## gate, buried chests, ambushes, lockdown, trap pit, acid, the Warden
## clear condition and the exit portal scorecard. Node lookups go through
## the Zone containers and stable gameplay names from the generator
## (tools/gen_stage01_v2.py) — never legacy layout coordinates.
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

func ground_y(x: float, z: float, from_y: float = 16.0) -> float:
	var space = root.get_world_3d().direct_space_state
	var q = PhysicsRayQueryParameters3D.create(Vector3(x, from_y, z), Vector3(x, -8, z))
	var hit = space.intersect_ray(q)
	if hit.is_empty():
		return -999.0
	return hit["position"].y

func ray_hit(from: Vector3, to: Vector3) -> Dictionary:
	var space = root.get_world_3d().direct_space_state
	return space.intersect_ray(PhysicsRayQueryParameters3D.create(from, to))

func find_by_prefix(node: Node, prefix: String) -> Node:
	for c in node.get_children():
		if c.name.begins_with(prefix):
			return c
		var deep = find_by_prefix(c, prefix)
		if deep != null:
			return deep
	return null

func zone_count(zone: Node) -> int:
	var n: int = 0
	var stack: Array = [zone]
	while not stack.is_empty():
		var cur: Node = stack.pop_back()
		if cur.is_in_group("enemies") or cur.is_in_group("ambush_grave"):
			n += 1
		if cur is AmbushLockdown:
			n += cur.wave_total
		for c in cur.get_children():
			stack.append(c)
	return n

func _run() -> void:
	var cfg: TuningConfig = load("res://config/tuning.tres")
	var layout = load("res://src/world/stages/stage_01_layout.gd")
	var validator = load("res://src/core/stage_validator.gd")
	var jump_metrics = load("res://src/core/jump_metrics.gd")
	check(validator.validate_level(layout.validator_checks(), cfg).is_empty(), "stage 1 v2 layout passes jump validator (critical-path gaps/steps)")

	var stage: Node = load("res://src/world/stages/stage_01_graveyard.tscn").instantiate()
	root.add_child(stage)
	var p = stage.get_node("Player")
	p.input_locked_for_test = true
	for n in ["Player", "HUD", "Warden", "ExitPortal", "Stage01V2Terrain", "HazardBasin",
			"Zone1", "Zone2", "Zone3", "Zone4", "Zone5", "Zone6", "Zone7"]:
		check(stage.get_node_or_null(n) != null, "stage has " + n)
	for n in ["Zone1/Dressing/Mausoleum", "Zone1/ChestPocket", "Zone1/ChestPlaza", "Zone1/Shrine1",
			"Zone2/ChestOverlook", "Zone3/ChestAlcove", "Zone4/Bell1", "Zone4/Bell2",
			"Zone4/SealedGate", "Zone4/Captain", "Zone4/SoulPedestal", "Zone4/ChestUndercroft", "Zone4/Shrine2", "Zone5/Shrine4",
			"Zone6/ChestDeck",
			"Zone5/ChestTrap", "Zone5/ChestNook", "Zone5/AmbushLockdown",
			"Zone6/RollingBell", "Zone7/ChestSummit", "Zone7/Shrine3"]:
		check(stage.get_node_or_null(n) != null, "stage has " + n)
	check(layout.zone_enemy_counts() == [2, 7, 1, 6, 8, 3, 1], "layout roster is 2/7/1/6/8/3/1")
	for i in 40:
		await physics_frame
	check(p.is_on_floor(), "player lands at stage spawn")
	# Audio wiring regression: the AudioManager readies BEFORE
	# the player in tree order — its world hookup must still
	# land (deferred), or the stage plays BGM with every
	# signal-driven cue (swings, barks, hits) unconnected.
	var stage_am = stage.get_node("AudioManager")
	check(stage_am._player != null, "stage audio: manager connected to the player after ready")
	# Same tree-order trap for CombatVfx (it readies before the
	# Player too): its deferred hookup must land or the stage
	# gets no slash arcs, loot fountains or reticle at all.
	check(stage.get_node("CombatVfx")._player != null, "stage vfx: CombatVfx connected to the player after ready")
	# Phase D: emerald mist quads drift over the Acid Bog
	# (built by stage_01.gd, count from tuning, all over the bog
	# rect around the AcidBog disc at (-4, -20)).
	var mist = stage.get_node_or_null("BogMist")
	check(mist != null and mist.get_child_count() == cfg.bog_mist_count, "bog mist: tuning-count quads built over the Acid Bog")
	var mist_in_area: bool = mist != null
	if mist != null:
		for q in mist.get_children():
			var gp: Vector3 = (q as Node3D).global_position
			if gp.x < -16.0 or gp.x > 8.0 or gp.z < -30.0 or gp.z > -10.0:
				mist_in_area = false
	check(mist_in_area, "bog mist: every quad hangs over the bog area")
	# Sealed gate teaching: standing before the locked gate
	# raises the HUD's key-required element (glyph + title +
	# who holds it; no floating billboard).
	var gate_hud = stage.get_node("HUD")
	p.global_position = Vector3(27, 6, -34)
	for i in 20:
		await physics_frame
	check(gate_hud.key_prompt.visible, "gate prompt: locked gate raises the key-required UI")
	check(gate_hud.key_prompt_sub.text.contains("CAPTAIN"), "gate prompt: key UI names the keybearer nearby")
	p.global_position = Vector3(-38, 1, 20)
	for i in 20:
		await physics_frame
	check(not gate_hud.key_prompt.visible and gate_hud.prompt_label.text == "", "gate prompt: key UI clears when the player walks away")
	# Buried chest teaching: the seal explains itself nearby, a
	# sword hit is refused (not silent), a plunge opens it.
	var chest = stage.get_node("Zone1/ChestPlaza")
	# On top of the seal: the prompt radius shrank to 1.9 m on
	# 2026-12-01 (a buried chest is a secret — it must not
	# announce itself from 4 m away / through floors).
	p.global_position = Vector3(-31.8, 1.5, 24.8)
	for i in 20:
		await physics_frame
	check(gate_hud.prompt_label.text.contains("PLUNGE"), "chest prompt: buried chest names the plunge nearby")
	check(chest.take_hit(10, p.global_position, {}) == false and not chest.opened, "chest: sword hit refused, stays sealed")
	# (Plunge-open + payout are covered by the suite's own
	# starter-pocket chest segment below; opening a second chest
	# here would skew its secrets-found count.)

	# Menu overlay must never block automated runs.
	var overlay = stage.get_node("MenuOverlay")
	check(not overlay.title_shown and not paused, "menu overlay skips automated runs (no title, no pause)")
	overlay.toggle_pause()
	check(paused and overlay.pause_shown, "pause menu toggles tree pause on")
	overlay.toggle_pause()
	check(not paused and not overlay.pause_shown, "pause menu resumes cleanly")

	# Roster: stage counters + per-zone containers agree with the layout.
	check(stage.total_enemies == 28, "mastery total counts 28 enemies (placed + ambush + lockdown waves; crows removed 2026-12-01)")
	check(stage.total_secrets == 10, "stage holds 10 secrets (9 buried chests + the soul vault)")
	var counts: Array = []
	for zi in 7:
		var zc: int = zone_count(stage.get_node("Zone" + str(zi + 1)))
		if zi == 6:
			zc += 1  # the Warden stands at root and belongs to Zone 7
		counts.append(zc)
	check(counts == layout.zone_enemy_counts(), "per-zone roster matches layout " + str(counts))

	# Floors: every zone's ground is where the design puts it.
	check(absf(ground_y(-34, 16) - 0.0) < 0.5, "zone 1 courtyard floor at Y 0")
	check(absf(ground_y(-31, -21) - 2.2) < 0.6, "zone 2 meadow floor at Y +2.2")
	var bog_y: float = ground_y(-7, -22)
	check(bog_y > -1.7 and bog_y < -0.3, "zone 3 bog floor sunken below the courtyard")
	check(absf(ground_y(31, -28) - 5.0) < 0.7, "zone 4 top terrace floor at Y +5")
	check(absf(ground_y(30, -62, 9.0) - 6.0) < 0.2, "zone 5 catacomb hall floor at Y 6")
	check(absf(ground_y(43, -56, 9.0) - 6.0) < 0.2, "zone 5 exit corridor floor at Y 6")
	check(absf(ground_y(51.72, -58.58) - 7.38) < 0.25, "zone 6 causeway mid-slope at Y +7.4 (S1 deck removed 2026-12-02)")
	check(absf(ground_y(49, -56) - 6.0) < 0.3, "zone 6 crypt exit threshold clear at Y 6 (no deck over the door)")
	check(absf(ground_y(58, -79) - 9.8) < 0.6, "zone 7 summit arena floor at Y +9.8")
	check(absf(ground_y(-11, -33) - 4.6) < 0.7, "zone 3 alcove shelf at Y +4.6")
	check(absf(ground_y(16, -6) + 1.5) < 0.5, "zone 4 undercroft pit floor at Y -1.5")
	# (16.9,-61.6): bare pit floor — the chest moved to the SW
	# corner and the exit ramp covers the pit's centre-east.
	check(absf(ground_y(16.9, -61.6, 5.6) - 4.4) < 0.35, "zone 5 trap pit floor at Y 4.4")

	# The catacombs are a true roofed pass-through: roof overhead, open
	# facade doorway, open exit corridor through the east arch.
	# Roof slab top is 9.75 since 2026-12-01 (slab lowered so its
	# underside, 9.25, stays below the 9.8 ceiling visual and the
	# camera boom can no longer park above the ceiling).
	check(ground_y(30, -62, 14.0) > 9.5, "catacomb hall is roofed (ray from above stops at the roof)")
	check(stage.get_node_or_null("Zone5/Dressing/Ceiling") != null, "catacombs have a visible ceiling from inside (roof tiles are single-sided)")
	# Interior readability (Kazuo, 2026-11-30 23:27): the knight
	# carries an ember glow, and zone 5 pools lantern light on
	# every room's floor with candle pairs at the thresholds.
	var ember_light = p.get_node_or_null("EmberLight")
	check(ember_light != null and ember_light.omni_range >= 4.5, "player carries an ember light (dark interiors stay readable)")
	var z5_lanterns: int = 0
	var z5_candles: int = 0
	for c in stage.get_node("Zone5/Dressing").get_children():
		if c.scene_file_path.contains("lantern_standing"):
			z5_lanterns += 1
		if c.scene_file_path.contains("candle_triple"):
			z5_candles += 1
	check(z5_lanterns >= 6, "catacomb rooms have standing lantern light pools (x%d)" % z5_lanterns)
	check(z5_candles >= 12, "doorway thresholds are candle-marked (x%d clusters)" % z5_candles)
	check(ray_hit(Vector3(30, 7, -36), Vector3(30, 7, -39.9)).is_empty(), "facade doorway is open (no wall collision in the door segment)")
	var exit_ray = ray_hit(Vector3(37, 8.6, -56), Vector3(49.5, 8.6, -56))
	check(exit_ray.is_empty() or Vector3(exit_ray["position"]).x > 48.5, "exit corridor runs open to the east arch (pass-through, not a dead end)")

	# A passage must LOOK like a passage (Kazuo, 2026-11-30 23:02,
	# standing before the catacombs entrance: "its blocked"). The
	# physics checks above passed while every zone-5 passage wore
	# wall_arched - a FILLED bricked-arch panel (20/20 doorway-zone
	# triangle coverage), not a hole. Passages now wear
	# wall_doorway_sides (a frame with a real hole), solid "A"
	# segments wear plain wall, and wall_arched is banned in zone 5.
	var z5_arched: int = 0
	var z5_doorframes: int = 0
	for c in stage.get_node("Zone5/Dressing").get_children():
		if c.scene_file_path.contains("wall_arched"):
			z5_arched += 1
		if c.scene_file_path.contains("wall_doorway_sides"):
			z5_doorframes += 1
	check(z5_arched == 0, "zone 5 has no bricked-arch (wall_arched) segments - passages must look open")
	check(z5_doorframes >= 4, "zone 5 passages wear real open door frames (wall_doorway_sides x%d)" % z5_doorframes)
	check(not ray_hit(Vector3(26, 7, -36), Vector3(26, 7, -44)).is_empty(), "facade solid segment west of the door stays solid")
	check(not ray_hit(Vector3(34, 7, -36), Vector3(34, 7, -44)).is_empty(), "facade solid segment east of the door stays solid")
	check(ray_hit(Vector3(30, 7.2, -50), Vector3(30, 7.2, -58)).is_empty(), "hall south doorway is open")
	check(ray_hit(Vector3(16, 7.2, -60), Vector3(24, 7.2, -60)).is_empty(), "hall west doorway is open")

	# Perimeter: progression ridges and valley rims tower over the playfield.
	check(ground_y(18, -34.5) > 9.5, "sealed-gate west ridge blocks the terrace shortcut")
	check(ground_y(45, -37) > 9.5, "sealed-gate east ridge blocks the terrace shortcut")
	check(ground_y(5, -35) > 8.5, "bog north rim ridge seals the bog from the mesa")
	check(ground_y(-63, 16) > 8.0, "valley rim rises unclimbable west of the starter pocket")
	check(ground_y(-34, 36) > 8.0, "valley rim rises unclimbable south of the courtyard")

	# Atmosphere + terrain material: moonlit fog, textured shader terrain.
	var env_res = stage.get_node("WorldEnvironment").environment
	check(env_res.fog_enabled and env_res.fog_height_density > 0.0, "moonlit depth fog + valley height mist enabled")
	var terrain_root = stage.get_node("Stage01V2Terrain")
	var terrain_mi: MeshInstance3D = null
	var tstack: Array = [terrain_root]
	while not tstack.is_empty() and terrain_mi == null:
		var cur: Node = tstack.pop_back()
		if cur is MeshInstance3D:
			terrain_mi = cur
		for c in cur.get_children():
			tstack.append(c)
	check(terrain_mi != null and terrain_mi.material_override is ShaderMaterial, "terrain renders through the textured blend shader (no flat vertex-color blobs)")
	var t_colors: PackedColorArray = terrain_mi.mesh.surface_get_arrays(0)[Mesh.ARRAY_COLOR]
	var palette := {}
	for c in t_colors:
		palette[Vector3(snappedf(c.r, 0.05), snappedf(c.g, 0.05), snappedf(c.b, 0.05))] = true
	check(t_colors.size() > 1000 and palette.size() >= 4, "terrain carries blend weights for grass/dirt/cobble/bog")

	# Particle fire: a courtyard torch burns with CPU particles + real light.
	var fire = find_by_prefix(stage.get_node("Zone1"), "TorchFire")
	check(fire != null, "courtyard torch fire prefab placed")
	if fire != null:
		var flame = fire.get_node_or_null("Flame") as CPUParticles3D
		var embers = fire.get_node_or_null("Embers") as CPUParticles3D
		var lamp = fire.get_node_or_null("Light") as OmniLight3D
		check(flame != null and flame.emitting and flame.mesh != null, "torch flame is emitting CPU particles (no yellow cone)")
		check(embers != null and embers.emitting, "torch embers rise")
		check(lamp != null and lamp.light_energy > 0.5 and lamp.omni_range > 1.0, "torch carries a warm omni light")

	# Double-jump exploration contracts (validator covers single jumps).
	var dj: float = jump_metrics.double_jump_height(cfg.jump_velocity, cfg.double_jump_scale, cfg.gravity)
	var boulder_top: float = ground_y(-36, -8)
	var boulder_base: float = ground_y(-32.5, -8)
	check(boulder_top - boulder_base > 1.1 and boulder_top - boulder_base <= dj * 0.9, "meadow boulder is climbable within double-jump reach")
	var board_body = stage.get_node_or_null("Zone2/Dressing/SpringboardBody")
	check(board_body != null, "springboard collision slab placed")
	var board_top: float = board_body.global_position.y + 0.175
	check(board_top - ground_y(-17.4, -23.9) > 0.5, "springboard slab stands proud of the terrain beside it (not buried)")
	var ledge_top: float = ground_y(-16.5, -31.5)
	check(ledge_top - board_top > 0.3 and ledge_top - board_top <= dj, "springboard reaches the golden-chest overlook within double-jump reach")

	# Shrine 1: checkpoint + shield repair + gold banking + armor restore.
	p.invuln_left = 99.0
	p.shield_broken = true
	p.shield_durability = 0.0
	p.unbanked_gold = 50
	p.armor.tier = 1  # BOXERS going in: first discovery restores Silver
	p.global_position = stage.get_node("Zone1/Shrine1").global_position + Vector3(0, 0.3, 0)
	for i in 10:
		await physics_frame
	check(p.armor.tier == 2, "shrine restores armor to Silver on first discovery")
	check(not p.shield_broken and p.shield_durability == p.cfg.shield_max_durability, "shrine repairs broken shield")
	check(p.banked_gold == 50 and p.unbanked_gold == 0, "shrine banks gold")
	check(p.checkpoint_position.distance_to(stage.get_node("Zone1/Shrine1").global_position) < 3.5, "shrine sets checkpoint")
	p.armor.tier = 1
	stage.get_node("Zone1/Shrine1")._on_body(p)
	check(p.armor.tier == 1, "shrine armor restore is one-time (re-touch does not farm armor)")
	p.invuln_left = 0.0

	# Cross-to-interact at the shrine: entry registered the
	# shrine as the active interactable and the prompt names
	# Cross / F; one delivered press opens the shop through
	# the shared entry and consumes the registration.
	var shrine1 = stage.get_node("Zone1/Shrine1")
	check(p.interact_prompt_active() and p.current_interactable == shrine1,
			"shrine prompt: entry registers the shrine as the active interactable")
	check(gate_hud.prompt_label.text == "PRESS CROSS / F — SHRINE OFFERINGS",
			"shrine prompt: names Cross / F")
	p.jump_buffer_age = -1.0
	check(p.do_interact_press() and shrine1._shop.is_open(),
			"shrine prompt: Cross press opens the offerings shop")
	check(p.jump_buffer_age < 0.0 and not p.interact_prompt_active(),
			"shrine prompt: the interact consumed the prompt - no jump buffered")
	shrine1._shop.close()
	check(not paused and not shrine1._shop.is_open(), "shrine prompt: shop closed again (tree unpaused)")

	# Zone 3 spitter lobs a projectile at a player on the bog shore.
	var spitter = find_by_prefix(stage.get_node("Zone3"), "Spitter")
	check(spitter != null, "zone 3 bog spitter placed")
	p.global_position = spitter.global_position + Vector3(5, 0.5, 0)
	p.invuln_left = 99.0
	var saw_ball: bool = false
	for i in 220:
		await physics_frame
		if get_nodes_in_group("projectiles").size() > 0:
			saw_ball = true
			break
	check(saw_ball, "bog spitter lobs projectile at player")
	p.invuln_left = 0.0

	# Acid: lethal (Kazuo, 2026-11-30 23:29) - the pond is a
	# death + checkpoint respawn, not a 1-tier slap.
	p.hurt_left = 0.0
	var deaths_acid: int = stage.deaths
	p.global_position = Vector3(-6, -0.4, -15.5)
	p.velocity = Vector3.ZERO
	for i in 15:
		await physics_frame
	check(stage.deaths == deaths_acid + 1 and p.global_position.distance_to(p.checkpoint_position) < 2.0, "acid kills: death + checkpoint respawn")

	# Acid environmental kill: a skeleton in the pool melts instantly and
	# the kill is credited to the player.
	var kills_acid: int = stage.kills
	var skel_acid = find_by_prefix(stage.get_node("Zone1"), "Skeleton")
	skel_acid.global_position = Vector3(-6, -0.4, -15.5)
	skel_acid.velocity = Vector3.ZERO
	var melted: bool = false
	for i in 30:
		await physics_frame
		if not is_instance_valid(skel_acid) or skel_acid.dead:
			melted = true
			break
	check(melted, "a skeleton entering acid dies immediately (environmental kill)")
	check(stage.kills == kills_acid + 1, "acid kill feeds the mastery kill counter")

	# Bells + sealed gate (Part 2 rule): the bells feed the soul
	# vault now — the gate wants the Captain's key, not the bells.
	# Boomerang snipes bell 1; bell 2 is plunge-only.
	var gate = stage.get_node("Zone4/SealedGate")
	var bell1 = stage.get_node("Zone4/Bell1")
	var bell2 = stage.get_node("Zone4/Bell2")
	var pedestal = stage.get_node("Zone4/SoulPedestal")
	check(not gate.unlocked, "sealed gate starts locked")
	check(gate.require_key, "sealed gate uses the key rule in Stage 1")
	check(not pedestal.is_revealed and not pedestal.get_node("Sword").visible, "soul vault starts dormant (bare plinth, no sword)")
	check(bell2.take_hit(10, p.global_position, {"plunge": false}) == false and not bell2.has_rung, "plunge bell ignores melee hits")
	p.invuln_left = 99.0
	p.global_position = Vector3(14, 2.6, -14)
	p.velocity = Vector3.ZERO
	for i in 40:
		await physics_frame
		if p.is_on_floor():
			break
	p.repair_shield()
	var bd: Vector3 = bell1.global_position - p.global_position
	# BodyPivot yaw is local; the player root carries the spawn yaw.
	p.get_node("BodyPivot").rotation.y = atan2(-bd.x, -bd.z) - p.global_rotation.y
	p.try_throw_shield()
	var sniped: bool = false
	for i in 90:
		await physics_frame
		if bell1.has_rung:
			sniped = true
			break
	check(sniped, "shield boomerang snipes bell 1 from terrace 1")
	check(not gate.unlocked, "gate stays sealed after 1 of 2 bells")
	check(not pedestal.is_revealed, "soul vault stays dormant after 1 of 2 bells")
	check(bell2.take_hit(20, p.global_position, {"plunge": true}) and bell2.has_rung, "plunge rings bell 2")
	check(pedestal.is_revealed and pedestal.get_node("Sword").visible, "both bells reveal the Soul Greatsword pedestal")
	check(not gate.unlocked and not gate.get_node("Collision").disabled, "gate stays sealed after both bells (the key rules now)")
	p.invuln_left = 0.0

	# Buried chest (starter pocket): plunge-only, pays gold + spirits.
	var chest1 = stage.get_node("Zone1/ChestPocket")
	var gold0: int = p.unbanked_gold
	var spirits0: int = p.spirits
	check(chest1.take_hit(10, p.global_position, {"plunge": false}) == false and not chest1.opened, "buried chest ignores melee hits")
	check(chest1.take_hit(20, p.global_position, {"plunge": true}) and chest1.opened, "buried chest opens on plunge")
	check(p.unbanked_gold == gold0 + 30, "buried chest awards +30 gold")
	check(p.spirits == spirits0 + 12, "buried chest awards +12 spirits")
	check(stage.secrets_found == 1 and stage.total_secrets == 10, "secret_found counted (1 of 10 secrets)")

	# --- Part 2: the Captain's key opens the gate; the revealed
	# vault grants the Soul Greatsword. ---
	var captain = stage.get_node("Zone4/Captain")
	check(captain.hp_max == cfg.captain_hp, "stage captain carries the tuning HP")
	var cap_key_mount = captain.get_node("KeyMount")
	check(cap_key_mount.scale.x >= 1.6, "captain: Belfry Key mount scaled up so the key reads at range")
	p.invuln_left = 99.0  # terrace guards must not interrupt the flow
	# Without the key, standing before the gate changes nothing.
	p.global_position = Vector3(27, 6, -34)
	p.velocity = Vector3.ZERO
	for i in 20:
		await physics_frame
	check(not gate.unlocked, "gate ignores a knight without the key")
	check(gate_hud.key_prompt.visible and gate_hud.key_prompt_sub.text.contains("CAPTAIN"), "gate prompt: key UI names the Crypt Captain")
	check(not gate_hud.art.has_key, "HUD key indicator: hidden before the key is claimed")
	# Slay the Captain from behind his shield and take the key
	# (attacker position behind him: the shield never engages).
	var behind_cap: Vector3 = captain.global_position + captain.global_transform.basis.z * 2.0
	captain.take_hit(999, behind_cap, {"heavy": true})
	var key_got_s1: bool = false
	for i in 240:
		await physics_frame
		if p.has_gate_key:
			key_got_s1 = true
			break
	check(key_got_s1, "the Captain's GateKey magnet-collects in the stage")
	check(gate_hud.art.has_key and gate_hud.art.key_count == 1, "HUD key indicator: shows the Belfry Key once claimed")
	# The key survives the checkpoint respawn path untouched.
	PlayerCombat.respawn(p)
	check(p.has_gate_key, "belfry key survives the checkpoint respawn")
	# Claim the vault: the Greatsword unlocks AND equips, and
	# the pedestal counts as a stage secret.
	var secrets_before: int = stage.secrets_found
	p.global_position = pedestal.global_position + Vector3(0, 0.4, 0)
	p.velocity = Vector3.ZERO
	var claimed_s1: bool = false
	for i in 60:
		await physics_frame
		if pedestal.claimed:
			claimed_s1 = true
			break
	check(claimed_s1, "touching the revealed pedestal claims it")
	check(p.arsenal.is_unlocked(ArsenalState.SOUL_GREATSWORD), "pedestal unlocks the Soul Greatsword in the Arsenal")
	check(p.arsenal.equipped == ArsenalState.SOUL_GREATSWORD, "pedestal equips the Soul Greatsword")
	check(stage.secrets_found == secrets_before + 1, "the soul vault counts as a stage secret")
	# With the key in hand, approaching the gate opens it.
	p.global_position = Vector3(27, 6, -34)
	p.velocity = Vector3.ZERO
	for i in 30:
		await physics_frame
	check(gate.unlocked and gate.get_node("Collision").disabled, "gate unlocks + drops collision for the keybearer")
	for i in 200:
		await physics_frame
	check(gate.is_open() and gate.global_position.y > gate.start_y + 3.9, "gate slides up 4 m once unlocked")
	p.invuln_left = 0.0

	# Breakable prop: shatters on one hit and pays its gold value.
	var prop1 = find_by_prefix(stage.get_node("Zone1"), "Breakable")
	check(prop1 != null, "courtyard breakable prop placed")
	if prop1 != null:
		var gold_prop0: int = p.unbanked_gold
		check(prop1.take_hit(10, p.global_position) and prop1.broken, "breakable prop shatters on a single sword hit")
		check(p.unbanked_gold == gold_prop0 + p.cfg.breakable_gold_value, "breakable prop pays its gold value")

	# Ambush grave (meadow): proximity springs a live skeleton that feeds
	# the Mastery kill counter.
	var kills0: int = stage.kills
	var amb = find_by_prefix(stage.get_node("Zone2"), "Ambush")
	check(amb != null, "meadow ambush grave placed")
	var foes0: int = get_nodes_in_group("enemies").size()
	p.invuln_left = 99.0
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
	p.invuln_left = 0.0

	# Catacomb lockdown: bars drop on entry, two waves, bars rise on clear.
	var lk = stage.get_node("Zone5/AmbushLockdown")
	var kills_lk: int = stage.kills
	p.invuln_left = 99.0
	p.global_position = Vector3(30, 6.3, -62)
	p.velocity = Vector3.ZERO
	var lk_on: bool = false
	for i in 40:
		await physics_frame
		if lk.triggered and lk.bars_down:
			lk_on = true
			break
	check(lk_on, "stepping into the catacomb heart drops the lockdown bars")
	check(lk.wave_enemies.size() == 2, "lockdown wave 1: 2 skeletons")
	# Phase A: lockdown spawns get the same VFX/audio hooks as
	# placed enemies (loot fountain + hit cues on death).
	var vfx_node = stage.get_node_or_null("CombatVfx")
	check(vfx_node != null and lk.wave_enemies[0].died.is_connected(vfx_node._on_enemy_died), "lockdown enemies are hooked into CombatVfx")
	check(lk.wave_enemies[0].has_meta("audio_hooked"), "lockdown enemies are hooked into the AudioManager")
	# Kill from BEHIND each enemy: the wave-2 boneguard turns toward the
	# player on spawn, and a frontal test hit races its shield arc
	# (dot 0.326 vs the 0.3 block threshold on 2026-11-30). Shield
	# blocking itself is covered by run_combat; this section tests the
	# lockdown wave/clear flow.
	for e in lk.wave_enemies.duplicate():
		e.take_hit(999, e.global_position + e.global_transform.basis.z)
	var wave2: bool = false
	for i in 60:
		await physics_frame
		if lk._wave == 2 and lk.wave_enemies.size() == 2:
			wave2 = true
			break
	check(wave2, "lockdown wave 2: boneguard + spitter")
	for e in lk.wave_enemies.duplicate():
		e.take_hit(999, e.global_position + e.global_transform.basis.z)
	var lk_clear: bool = false
	for i in 240:
		await physics_frame
		if lk.cleared and not lk.bars_down:
			lk_clear = true
			break
	check(lk_clear, "clearing both waves raises the bars with a chime")
	check(stage.kills == kills_lk + 4, "lockdown wave kills feed the mastery counter")

	# Death regression (P1, 2026-12-02): dying inside the hall
	# stands the lockdown down via death_begun, but the corpse
	# stays in the trigger box for the DeadState beat — the
	# dead-player guard must stop _physics_process re-triggering
	# (bars dropping + wave 1 respawning over the corpse).
	# (A cleared hall keeps triggered=true forever by design, so
	# hand-reset the full fresh-hall state to simulate a first
	# attempt that ends in death.)
	lk.cleared = false
	lk.triggered = false
	lk._wave = 0
	p.lives = 3
	p.invuln_left = 99.0
	p.global_position = Vector3(30, 6.3, -62)
	p.velocity = Vector3.ZERO
	var lk_on2: bool = false
	for i in 40:
		await physics_frame
		if lk.triggered and lk.bars_down:
			lk_on2 = true
			break
	check(lk_on2, "lockdown death test: hall re-arms and triggers for a fresh attempt")
	p.dramatic_death_for_test = true
	PlayerCombat.die(p)
	check(p.death_seq >= 0.0, "lockdown death test: dramatic DeadState entered inside the hall")
	check(not lk.triggered and not lk.bars_down, "lockdown death test: bars rise on death_begun")
	for i in 30:
		await physics_frame
	check(not lk.triggered and lk.wave_enemies.is_empty(), "lockdown death test: NO re-trigger while the player is dead inside the hall")
	var lk_respawned: bool = false
	for i in 160:
		await physics_frame
		if p.death_seq < 0.0:
			lk_respawned = true
			break
	check(lk_respawned, "lockdown death test: DeadState completes and the player respawns")
	p.dramatic_death_for_test = false
	p.invuln_left = 0.0

	# Secret wall: light hits thud off, heavy force shatters it open.
	var wall = find_by_prefix(stage.get_node("Zone5"), "SecretWall")
	check(wall != null, "catacomb secret wall placed")
	if wall != null:
		wall.take_hit(10, p.global_position, {})
		check(not wall.broken, "secret wall ignores a light sword hit")
		wall.take_hit(10, p.global_position, {"heavy": true})
		check(wall.broken, "secret wall shatters under a heavy hit (relic nook opens)")

	# Trap floor: stand on the slab and it drops you into the pit.
	var trap = find_by_prefix(stage.get_node("Zone5"), "TrapFloor")
	check(trap != null, "trap floor placed over the pit")
	p.global_position = Vector3(15.5, 6.5, -60)
	p.velocity = Vector3.ZERO
	var trap_dropped: bool = false
	for i in 200:
		await physics_frame
		# He lands on the exit ramp (top ~5.25 at the panel
		# centre) or the pit floor (4.4) — both are "in the pit":
		# well below the 6.0 room floor he started on.
		if not is_instance_valid(trap) and p.global_position.y < 5.45:
			trap_dropped = true
			break
	check(trap_dropped and p.is_on_floor(), "trap floor drops the player into the pit (below floor level)")
	p.invuln_left = 0.0

	# Ferry platforms oscillate across the gorge gap.
	var ferry = find_by_prefix(stage.get_node("Zone6"), "Ferry")
	check(ferry != null, "gorge ferry platform placed")
	if ferry != null:
		var f0: Vector3 = ferry.global_position
		var fmax: float = 0.0
		for i in 240:
			await physics_frame
			fmax = maxf(fmax, ferry.global_position.distance_to(f0))
		check(fmax > 0.5, "ferry platform travels its crossing")

	# Rolling bell periodically sweeps the first bridge deck.
	var bell = stage.get_node("Zone6/RollingBell")
	var bell_seen: bool = false
	for i in 600:
		await physics_frame
		if bell.visible:
			bell_seen = true
			break
	check(bell_seen, "rolling bell sweeps the causeway on its cycle")
	# The bell's warning chime must be positional: routed through the
	# global AudioManager pool it pinged the whole map every cycle.
	var chime = bell.get_node_or_null("Chime")
	check(chime is AudioStreamPlayer3D and chime.max_distance > 0.0 and chime.max_distance <= 40.0,
		"rolling bell chime is positional with a local range")
	check(chime != null and chime.stream != null, "rolling bell chime stream resolved")
	var am = stage.get_node("AudioManager")
	am.last_cue = ""
	bell._start_roll()
	await physics_frame
	check(am.last_cue != "bell_chime", "rolling bell roll start stays out of the global cue pool")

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
	var portal = stage.get_node("ExitPortal")
	var foes_before: int = portal.foes_remaining()
	check(foes_before >= 1, "portal seal counts the foes in its radius")
	warden.take_hit(999, warden.global_position + Vector3(1, 0, 0))
	await physics_frame
	await physics_frame
	check(not hud.boss_panel.visible, "boss bar still hidden after the gatekeeper falls")
	await physics_frame
	check(stage.cleared, "warden death clears the stage")
	# Maximo seal rule (2026-12-02): the Warden's fall alone
	# does NOT open the portal while another arena foe lives.
	if foes_before > 1:
		check(not portal.active,
			"portal stays sealed while an arena foe remains")
	for e in portal.foes_in_radius():
		e.take_hit(9999, e.global_position + Vector3(1, 0, 0))
	for i in 30:
		await physics_frame
	check(portal.active, "portal flares open when the arena is clear")
	# Portal dressing (audit 2026-12-02): the disc used to face
	# north/south, so from the arena the goal showed its thin
	# edge — a pale slab. It must face the arena (thin in X),
	# framed by its stone ring on a plinth.
	var disc_mi: MeshInstance3D = portal.get_node("Disc")
	var disc_aabb: AABB = disc_mi.global_transform * disc_mi.get_aabb()
	check(disc_aabb.size.x < disc_aabb.size.z,
		"portal disc faces the arena (thin in X, wide in Z)")
	check(portal.get_node_or_null("Ring") != null
		and portal.get_node_or_null("Base") != null,
		"portal wears its stone ring and plinth")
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
	check(stage.secrets_label.text == "SECRETS: 2/10", "scorecard lists secrets found")
	check(stage.gold_label.text.begins_with("GOLD BANKED:"), "scorecard lists gold")
	check(stage.time_label.text.begins_with("TIME:"), "scorecard lists time")
	# Stage-clear freeze + Maximo completion (Kazuo, 2026-12-01):
	# the game stops behind the scorecard, hidden chests get
	# their own discovered/total line, and a completion % lands.
	check(paused, "stage clear freezes the game behind the scorecard")
	check(stage.chests_label.text.begins_with("HIDDEN CHESTS:") and stage.chests_label.text.ends_with("/9"),
			"scorecard lists hidden chests discovered vs total")
	check(stage.completion_label.text.begins_with("COMPLETION:") and stage.completion_label.text.ends_with("%"),
			"scorecard shows a completion percentage")
	paused = false  # release the freeze for the segments below

	# Gorge basin: falling in is a death + checkpoint respawn.
	var deaths_basin: int = stage.deaths
	p.global_position = Vector3(56, -1.0, -64)
	p.velocity = Vector3.ZERO
	var basin_died: bool = false
	for i in 90:
		await physics_frame
		if stage.deaths == deaths_basin + 1:
			basin_died = true
			break
	check(basin_died and p.global_position.y > -2.0, "gorge basin death respawns at the checkpoint")

	# Fall safety net: out-of-world is a death + respawn, never endless.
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

	# Lethal fall (Kazuo, 2026-11-30 23:29): a long fall kills on
	# landing; an ordinary drop does not. The rule reads the
	# fall's height (peak vs landing), so the drops are set by
	# teleport height here.
	var deaths_drop: int = stage.deaths
	p.global_position = Vector3(-38, 1.4, 20)
	p.velocity = Vector3(0, -10, 0)
	for i in 20:
		await physics_frame
	check(stage.deaths == deaths_drop, "an ordinary drop is not lethal")
	var deaths_lethal: int = stage.deaths
	p.global_position = Vector3(-38, 12, 20)
	p.velocity = Vector3(0, -24, 0)
	for i in 40:
		await physics_frame
	check(stage.deaths == deaths_lethal + 1, "a fall from height kills on landing")


	# --- Relic + extra-life chest placement (Arcade pass) --------
	var cp1 = stage.find_child("ChestPocket")
	check(cp1 != null and cp1.relic_id == "flameblade", "chest: Pocket grants the Flameblade")
	var cp2 = stage.find_child("ChestOverlook")
	check(cp2 != null and cp2.relic_id == "storm_boomerang", "chest: Overlook grants the Storm Boomerang")
	var cp3 = stage.find_child("ChestDeck")
	check(cp3 != null and cp3.relic_id == "quake_plunge", "chest: Bell Approach grants the Quake Plunge")
	var cp4 = stage.find_child("ChestAlcove")
	check(cp4 != null and cp4.grants_extra_life, "chest: Alcove hides the extra life")

	print("---")
	print(total, " checks, ", failures, " failures")
	if failures == 0:
		print("STAGE1 PASSED")
		quit(0)
	else:
		print("STAGE1 FAILED")
		quit(1)
