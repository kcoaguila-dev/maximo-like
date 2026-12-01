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
	rng.seed = 1234567
	Engine.time_scale = 2.0
	DirAccess.make_dir_recursive_absolute("res://playtest_shots")
	log_file = FileAccess.open("res://playtest_shots/play_log.txt", FileAccess.WRITE)
	stage = load("res://src/world/stages/stage_01_graveyard.tscn").instantiate()
	root.add_child(stage)
	# One physics frame: subtree _ready calls land (player joins its
	# group), and the menu overlay's deferred skip check has not flushed
	# yet — set the test flag now so the title screen skips itself
	# instead of pausing the whole run.
	await physics_frame
	p = get_nodes_in_group("player")[0]
	p.input_locked_for_test = true
	for i in 30:
		await physics_frame
	await wait_s(1.0)
	log_line("=== PLAY RUN START (local build, scripted hands, no teleports) ===")
	state_line("spawn")
	await shot("spawn_courtyard")

	# --- Zone 1: courtyard skeletons come to us; fight, then north. ---
	await fight(25.0)
	await fight(20.0, 15.0)
	state_line("after Z1 fight")
	await shot("z1_after_fight")
	await goto(Vector3(7, 0, -6), 15.0)
	# Route learned from Attempt 1's deaths: the causeway stone first,
	# then branch east across the two meadow stones.
	await goto(Vector3(8, 0.3, -11), 14.0, true)
	await goto(Vector3(12, 0, -9), 12.0, true)
	await goto(Vector3(15.2, 0, -9), 12.0, true)

	# --- Zone 1B: meadow — ambush grave, brazier, trap floor. ---
	await goto(Vector3(19, 0, -5), 15.0)
	await fight(30.0)
	state_line("meadow ambush fight")
	await shot("meadow_ambush")
	await goto(Vector3(27, 0, -7), 12.0)  # brazier corner
	await goto(Vector3(31, 0, -11.8), 12.0)  # the trap slab
	await wait_s(2.5)
	state_line("trap room (fell in on purpose)")
	await shot("trap_room")
	await fight(25.0)
	await goto(Vector3(31, -3, -14.2), 12.0)
	await goto(Vector3(31, -2.2, -14.5), 12.0, true)
	await goto(Vector3(31, -1.4, -12.3), 12.0, true)
	await goto(Vector3(31, -0.7, -9.6), 12.0, true)
	await goto(Vector3(31, 0, -4), 12.0)
	state_line("climbed out of the trap room")
	await goto(Vector3(13.5, 0, -12.5), 15.0)
	await goto(Vector3(8, 0.3, -11), 12.0, true)

	# --- Zone 2: acid causeway, crow + spitter. ---
	await goto(Vector3(8, 0.3, -19), 18.0)
	await fight(35.0)
	state_line("Z2 causeway fight")
	await shot("z2_causeway")
	await goto(Vector3(8, 1.5, -31), 18.0, true)

	# --- Zone 3: terraces, bells, the sealed gate. ---
	await goto(Vector3(8, 1.5, -33), 12.0)
	await fight(30.0)
	await goto(Vector3(10, 3.0, -43), 18.0, true)
	await fight(30.0)
	state_line("Terrace2")
	# Snipe Bell1 with the boomerang (needs a charge; farm one if empty).
	var bell1: Node = stage.get_node("Bell1")
	if p.shield_durability <= 0.0 or p.shield_broken:
		log_line("  no throw charge for Bell1 — gate may stay shut")
	else:
		p.rig.lock_target = bell1
		p.rig.yaw = atan2(-(bell1.global_position.x - p.global_position.x), -(bell1.global_position.z - p.global_position.z))
		await wait_s(0.3)
		p.try_throw_shield()
		await wait_s(2.0)
		log_line("  Bell1 rung=%s" % str(bell1.has_rung))
	await shot("z3_bell_snipe")
	# Bell2: plunge-only, on its raised stone west of Terrace2.
	await goto(Vector3(4.2, 3.0, -40.5), 12.0)
	p.do_jump_press()
	await wait_s(0.35)
	p.do_plunge_press()
	await wait_s(1.2)
	log_line("  Bell2 rung=%s gate_open=%s" % [str(stage.get_node("Bell2").has_rung), str(stage.get_node("SealedGate").unlocked)])
	await goto(Vector3(14.6, 4.5, -50), 15.0, true)
	await goto(Vector3(19, 4.5, -47), 12.0)

	# --- Zone 4: gauntlet, platforms, brazier. ---
	await goto(Vector3(26.5, 4.5, -42), 15.0)
	await fight(35.0)
	state_line("Z4 west fight")
	await shot("z4_gauntlet")
	await goto(Vector3(32, 4.5, -45), 20.0, true)  # moving platforms trench
	await goto(Vector3(37, 4.5, -45), 15.0, true)
	await fight(30.0)
	state_line("Z4 east")

	# --- Zone 3B: catacombs — lockdown, bell lane, secret wall. ---
	await goto(Vector3(26.75, 4.5, -57), 15.0)
	await goto(Vector3(30, 3.75, -72), 18.0, true)
	await wait_s(1.0)
	await shot("catacomb_lockdown_start")
	await fight(60.0)
	state_line("lockdown survived")
	await shot("catacomb_after_lockdown")
	var lk: Node = stage.get_node("AmbushLockdown")
	log_line("  lockdown cleared=%s" % str(lk.cleared))
	await goto(Vector3(39, 3.75, -72), 15.0)
	# Secret wall: heavy hit 3 opens it.
	var wall: Node = stage.get_node("SecretWall1")
	p.rig.lock_target = wall
	for hit in 3:
		p.do_attack_press()
		await wait_s(0.4)
	await wait_s(0.5)
	log_line("  secret wall broken=%s" % str(not is_instance_valid(wall) or wall.broken))
	await goto(Vector3(46, 3.75, -72), 12.0)
	await shot("relic_nook")
	state_line("nook")
	# Back out: return steps to the Z4 door.
	await goto(Vector3(29.4, 3.75, -92), 18.0)
	await goto(Vector3(29.4, 3.75, -88), 10.0)
	await fight(20.0)
	await goto(Vector3(26.75, 4.5, -57), 20.0, true)
	state_line("back in Z4")

	# --- Zone 5: summit skirmish + the Gatekeeper. ---
	await goto(Vector3(37, 4.5, -45), 15.0)
	await goto(Vector3(46, 6.0, -44), 20.0, true)
	await shot("summit_arrival")
	await fight(75.0)
	state_line("summit fight end")
	await shot("summit_fight")
	var warden: Node = stage.get_node_or_null("Warden")
	log_line("  warden dead=%s stage_cleared=%s scorecard=%s" % [
		str(warden == null or warden.dead), str(stage.cleared), str(stage.scorecard_shown)])
	if warden and warden.dead:
		await goto(Vector3(59.5, 6.0, -44), 15.0)
		await wait_s(2.0)
		await shot("scorecard")
	log_line("=== PLAY RUN END ===")
	state_line("final")
	if log_file:
		log_file.close()
	quit(0)
