extends SceneTree
## Hands-on play probe: plays Stage 1 through the game's own input
## hooks (set_move / do_* — the same surface PlayerInput drives), with
## real physics, real enemies, no teleports. Logs a run diary and saves
## screenshots so a human can judge what the run actually looked like.

var stage: Node
var p: Node
var log_file: FileAccess
var shot_n: int = 0
var rng := RandomNumberGenerator.new()

func _initialize() -> void:
	_run()

func log_line(s: String) -> void:
	print(s)
	if log_file:
		log_file.store_line(s)
		log_file.flush()

func shot(label: String) -> void:
	await RenderingServer.frame_post_draw
	var img: Image = root.get_texture().get_image()
	shot_n += 1
	var path: String = "res://playtest_shots/play_%02d_%s.png" % [shot_n, label]
	img.save_png(path)
	log_line("SHOT " + path)

func state_line(tag: String) -> void:
	log_line("[%s] pos=%s armor_tier=%d kills=%d deaths=%d spirits=%d gold=%d shield=%.1f" % [
		tag, str(p.global_position), p.armor.tier, stage.kills, stage.deaths,
		p.spirits, p.unbanked_gold, p.shield_durability])

func steer_toward(target: Vector3, speed_scale: float = 1.0) -> void:
	var d: Vector3 = target - p.global_position
	d.y = 0.0
	if d.length() < 0.05:
		p.set_move(Vector2.ZERO)
		return
	p.rig.yaw = atan2(-d.x, -d.z)
	p.set_move(Vector2(0, -1) * speed_scale)

func stop() -> void:
	p.set_move(Vector2.ZERO)

## Walk (and hop) to a waypoint. Greedy steering with a progress
## watchdog: if the distance stops improving, sidestep + hop (the
## courtyard furniture wedges a straight-line walker).
func goto(target: Vector3, timeout_s: float = 18.0, jump_hint: bool = false) -> bool:
	var t: float = 0.0
	var stuck_t: float = 0.0
	var prog_t: float = 0.0
	var log_t: float = 0.0
	var side: float = 1.0
	var side_t: float = 0.0
	var best: float = 999.0
	while t < timeout_s:
		await physics_frame
		var dt: float = 1.0 / 60.0
		t += dt
		log_t += dt
		var dxz: Vector2 = Vector2(target.x - p.global_position.x, target.z - p.global_position.z)
		if dxz.length() < 1.1 and absf(target.y - p.global_position.y) < 1.6:
			stop()
			return true
		if dxz.length() < best - 0.3:
			best = dxz.length()
			prog_t = 0.0
		else:
			prog_t += dt
		if log_t > 3.0:
			log_t = 0.0
			log_line("  ..goto %s pos=%s dist=%.1f armor=%d deaths=%d" % [str(target), str(p.global_position), dxz.length(), p.armor.tier, stage.deaths])
		if side_t > 0.0:
			side_t -= dt
			var d: Vector3 = target - p.global_position
			d.y = 0.0
			d = d.normalized()
			var perp: Vector3 = Vector3(-d.z, 0, d.x) * side
			p.rig.yaw = atan2(-perp.x, -perp.z)
			p.set_move(Vector2(0, -1))
			if side_t <= 0.0:
				side = -side
			continue
		if prog_t > 2.2:
			prog_t = 0.0
			side_t = 0.55
			p.do_jump_press()
			continue
		steer_toward(target)
		var hv: float = Vector2(p.velocity.x, p.velocity.z).length()
		if hv < 0.7 and p.is_on_floor():
			stuck_t += dt
		else:
			stuck_t = 0.0
		if (jump_hint and dxz.length() < 2.3 and p.is_on_floor()) or stuck_t > 0.55:
			p.do_jump_press()
			stuck_t = 0.0
	stop()
	log_line("  goto TIMEOUT -> %s pos=%s" % [str(target), str(p.global_position)])
	return false

func nearest_enemy(max_dist: float) -> Node:
	var best: Node = null
	var bd: float = max_dist
	for e in get_nodes_in_group("enemies"):
		if e.dead:
			continue
		if p.rig.lock_target != null and (not is_instance_valid(p.rig.lock_target) or p.rig.lock_target.dead):
			p.rig.lock_target = null
		var d: float = p.global_position.distance_to(e.global_position)
		if d < bd:
			bd = d
			best = e
	return best

## Fight whatever is near until the area is clear or time runs out.
func fight(timeout_s: float = 30.0, radius: float = 11.0) -> void:
	var t: float = 0.0
	var atk_cd: float = 0.0
	var clear_t: float = 0.0
	var tier_seen: int = p.armor.tier
	while t < timeout_s:
		await physics_frame
		t += 1.0 / 60.0
		atk_cd -= 1.0 / 60.0
		var e: Node = nearest_enemy(radius)
		if e == null:
			clear_t += 1.0 / 60.0
			stop()
			if clear_t > 1.2:
				return
			continue
		clear_t = 0.0
		if p.armor.tier < tier_seen:
			tier_seen = p.armor.tier
			log_line("  ARMOR LOST -> tier %d (fighting %s)" % [tier_seen, e.name])
		var d: float = p.global_position.distance_to(e.global_position)
		# Flying or turret targets at range: boomerang answers.
		if d > 2.6 and d < 8.5 and p.shield_durability > 0.0 and not p.shield_broken and (e is BelfryCrow or e is GraveSpitter):
			if p.rig.lock_target != e:
				p.rig.lock_target = e
			p.try_throw_shield()
			atk_cd = 0.4
			continue
		if d > 1.8:
			if p.rig.lock_target != e:
				p.rig.lock_target = e
			steer_toward(e.global_position)
		else:
			stop()
			if p.rig.lock_target != e:
				p.rig.lock_target = e
			# Telegraph incoming: coin-flip dodge, else press the attack.
			if e.windup > 0.05 and atk_cd <= 0.0 and rng.randf() < 0.45:
				p.do_dodge_press()
				atk_cd = 0.5
			elif atk_cd <= 0.0:
				p.do_attack_press()
				atk_cd = 0.34
	log_line("  fight TIMEOUT (kills=%d)" % stage.kills)

func wait_s(s: float) -> void:
	var t: float = 0.0
	while t < s:
		await physics_frame
		t += 1.0 / 60.0

func _run() -> void:
	rng.seed = 424242
	Engine.time_scale = 2.0
	DirAccess.make_dir_recursive_absolute("res://playtest_shots")
	log_file = FileAccess.open("res://playtest_shots/play_log.txt", FileAccess.WRITE)
	stage = load("res://src/world/stages/stage_01_graveyard.tscn").instantiate()
	root.add_child(stage)
	await physics_frame
	p = get_nodes_in_group("player")[0]
	p.input_locked_for_test = true
	for i in 30:
		await physics_frame
	await wait_s(1.0)
	log_line("=== PLAY RUN v2 (local build, scripted hands, no teleports) ===")
	state_line("spawn")
	await shot("spawn_courtyard")

	# --- Zone 1: courtyard ---
	await fight(25.0)
	await goto(Vector3(-28, 0, 20), 10.0)  # Shrine1: bank + heal + checkpoint
	state_line("after Z1")
	await shot("z1_courtyard")

	# --- Zone 2: meadow ---
	await goto(Vector3(-34, 0, 4), 15.0)
	await goto(Vector3(-31, 0, -8), 15.0)
	await fight(40.0)
	state_line("after Z2 meadow")
	await shot("z2_meadow")

	# --- Zone 3: the bog. Acid is lethal now - stones only. ---
	await goto(Vector3(-14, 0, -16), 12.0)
	for sx in [[-13, -18], [-9.5, -20.5], [-6, -19], [-2.5, -21.5], [1.5, -22.5]]:
		await goto(Vector3(sx[0], -0.5, sx[1]), 10.0, true)
	await shot("z3_bog_crossing")
	await goto(Vector3(7, 0, -26), 12.0, true)
	state_line("after Z3 bog")

	# --- Zone 4: terraces, bells, gate ---
	await goto(Vector3(15, 0, -21), 15.0)
	await fight(40.0)
	state_line("after Z4 terrace fight")
	var bell1: Node = stage.get_node("Zone4/Bell1")
	p.rig.lock_target = bell1
	face_bell(bell1)
	p.do_attack_press()
	await wait_s(0.8)
	log_line("  Bell1 rung=%s" % str(bell1.has_rung))
	await goto(Vector3(26, 0, -28), 12.0)
	await fight(30.0)
	var bell2: Node = stage.get_node("Zone4/Bell2")
	await goto(Vector3(27, 0, -28.6), 10.0)
	face_bell(bell2)
	p.do_jump_press()
	await wait_s(0.35)
	p.do_plunge_press()
	await wait_s(1.4)
	log_line("  Bell2 rung=%s gate_unlocked=%s" % [str(bell2.has_rung), str(stage.get_node("Zone4/SealedGate").unlocked)])
	await shot("z4_gate")

	# --- Zone 5: catacombs ---
	await goto(Vector3(30, 0, -38), 12.0)
	await goto(Vector3(30, 6, -44), 12.0)
	await goto(Vector3(30, 6, -53), 12.0)
	await fight(50.0)
	state_line("after Z5 hall fight")
	await shot("z5_catacombs_hall")
	await goto(Vector3(41.5, 6, -52), 12.0)  # Shrine4 in the exit corridor
	await goto(Vector3(49, 6, -56), 10.0)
	await goto(Vector3(54, 0, -57), 12.0, true)
	state_line("after Z5 exit")

	# --- Zones 6-7: bridge decks, summit, the Warden ---
	await goto(Vector3(56, 0, -63), 15.0, true)
	await fight(35.0)
	await goto(Vector3(58.5, 0, -70.5), 12.0)  # Shrine3
	await goto(Vector3(60, 0, -73), 10.0)
	await fight(70.0, 14.0)
	state_line("summit fight end")
	await shot("z7_summit")
	var warden: Node = stage.get_node_or_null("Warden")
	log_line("  warden dead=%s stage_cleared=%s" % [str(warden == null or warden.dead), str(stage.cleared)])
	log_line("=== PLAY RUN END ===")
	state_line("final")
	if log_file:
		log_file.close()
	quit(0)

func face_bell(b: Node) -> void:
	var d: Vector3 = b.global_position - p.global_position
	p.rig.yaw = atan2(-d.x, -d.z)
