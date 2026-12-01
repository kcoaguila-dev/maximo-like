extends SceneTree
## Bot playthrough of Stage 1 using ONLY the player's public API
## (set_move / do_jump_press / do_attack_press / do_plunge_press /
## try_throw_shield) — the same calls PlayerInput makes from real input.
## Player-like tactics: kill spitters first, plunge shielded boneguards,
## jump boss shockwave rings. Between fights it follows the PATH waypoint
## list through the 5-zone S-curve (the stage is no longer a straight line).
## Logs progress honestly: kills, deaths, max x, shrines banked, boss/clear.

var frame: int = 0
var kills: int = 0
var deaths: int = 0
var max_x: float = -999.0
var air_jumps: int = 0
var last_enemy_count: int = 0
var last_tgt_d: float = 999.0
var stuck_frames: int = 0
var side_timer: int = 0
var wp_idx: int = 0
var wp_stuck: int = 0
var last_wp_d: float = 999.0

## Waypoints through the S-curve: courtyard -> acid causeway -> terraces
## -> bridge -> belfry gauntlet (trench crossing) -> summit stairs.
const PATH: Array = [
	Vector3(-12, 0, 3.5), Vector3(-6, 0, 0), Vector3(2, 0, -4), Vector3(7, 0, -6),
	Vector3(12, 0, -9), Vector3(17, 0, -8), Vector3(22, 0, -3), Vector3(28, 0, -1),
	Vector3(34, 0, 2), Vector3(36, 0, -4), Vector3(30, 0, -9), Vector3(22, 0, -11),
	Vector3(17, 0, -12), Vector3(13.5, 0, -12.5), Vector3(8, 0, -11),
	Vector3(8, 0, -14), Vector3(8, 0, -19), Vector3(8, 0, -23), Vector3(8, 0, -27),
	Vector3(8, 0, -33), Vector3(8, 0, -37), Vector3(8, 0, -42), Vector3(8, 0, -45), Vector3(5, 0, -49), Vector3(8, 0, -50),
	Vector3(15, 0, -50), Vector3(21, 0, -50), Vector3(25, 0, -52), Vector3(26.75, 0, -57),
	Vector3(28.5, 0, -62), Vector3(30, 0, -70), Vector3(30, 0, -80), Vector3(29.4, 0, -86),
	Vector3(29.4, 0, -91), Vector3(24, 0, -89), Vector3(20.5, 0, -84), Vector3(20.5, 0, -77),
	Vector3(20.5, 0, -70), Vector3(24, 0, -63), Vector3(25.5, 0, -58), Vector3(26.75, 0, -52),
	Vector3(26, 0, -47), Vector3(29, 0, -45), Vector3(32, 0, -45), Vector3(36, 0, -44),
	Vector3(40, 0, -44), Vector3(43, 0, -44), Vector3(46, 0, -38), Vector3(48, 0, -44), Vector3(52, 0, -44),
]

## set_move is camera-relative: convert a world-space direction into the
## input vector that produces it under the rig's current yaw.
func to_input(rig, world_dir: Vector3, scale: float) -> Vector2:
	var inv: Vector3 = Basis(Vector3.UP, -rig.yaw) * world_dir.normalized()
	return Vector2(inv.x, inv.z) * scale

func _initialize() -> void:
	_run.call_deferred()

func _nearest(enemies: Array, p, want_spitter: bool):
	var best = null
	var best_d: float = 999.0
	for e in enemies:
		if want_spitter and not (e is GraveSpitter):
			continue
		var d: float = p.global_position.distance_to(e.global_position)
		if d < best_d:
			best_d = d
			best = e
	return [best, best_d]

func _run() -> void:
	var stage: Node = load("res://src/world/stages/stage_01_graveyard.tscn").instantiate()
	root.add_child(stage)
	var p = stage.get_node("Player")
	p.input_locked_for_test = true
	var rig = p.get_node("CameraRig")
	rig.yaw = -PI / 2.0
	p.died.connect(func() -> void:
		deaths += 1
		# Respawn rewinds progress: re-acquire the path at the waypoint
		# nearest the checkpoint, or the bot beelines across the acid.
		var best_i: int = 0
		var best_d: float = 1e9
		for i in PATH.size():
			var d: float = p.checkpoint_position.distance_to(PATH[i])
			if d < best_d:
				best_d = d
				best_i = i
		wp_idx = best_i
		wp_stuck = 0)
	var warden = stage.get_node("Warden")
	var cleared: bool = false
	warden.boss_died.connect(func() -> void: cleared = true)
	last_enemy_count = get_nodes_in_group("enemies").size()
	for i in 30:
		await physics_frame
	while frame < 21600 and not cleared and deaths < 10:
		frame += 1
		await physics_frame
		var enemies: Array = get_nodes_in_group("enemies")
		if enemies.size() < last_enemy_count:
			kills += last_enemy_count - enemies.size()
		last_enemy_count = enemies.size()
		max_x = maxf(max_x, p.global_position.x)
		# Target: the nearest NON-spitter enemy within 6.5 m. Spitters sit on
		# pillars off the path — walking at them means walking into acid, so
		# they are only sniped opportunistically (below), never chased.
		var tgt = _nearest(enemies, p, false)
		if tgt[0] != null and (tgt[0] is GraveSpitter or tgt[1] > 6.5):
			tgt = [null, 999.0]
		# Opportunistic shield snipe: any enemy (spitters included) in range.
		if p.shield_durability > 0.0 and not p.shield_broken:
			var snipe = _nearest(enemies, p, false)
			if snipe[0] != null and snipe[1] < 10.0:
				var se: Vector3 = snipe[0].global_position - p.global_position
				p.get_node("BodyPivot").rotation.y = atan2(-se.x, -se.z)
				p.try_throw_shield()
		if tgt[0] != null:
			var e = tgt[0]
			var d: float = tgt[1]
			var to_e: Vector3 = e.global_position - p.global_position
			if p.shield_durability > 0.0 and not p.shield_broken:
				p.try_throw_shield()
			var speed_scale: float = 1.0 if d > 2.2 else (0.4 if d > 1.6 else 0.0)
			var mv: Vector2 = to_input(rig, to_e, speed_scale)
			# Unstick: if the target distance is not closing, sidestep.
			if d < last_tgt_d - 0.05:
				stuck_frames = 0
			else:
				stuck_frames += 1
			last_tgt_d = d
			if side_timer > 0:
				side_timer -= 1
				mv = mv.rotated(PI / 2.0)
			elif stuck_frames > 90 and d > 2.6:
				side_timer = 30
				stuck_frames = 0
			p.set_move(mv)
			p.get_node("BodyPivot").rotation.y = atan2(-to_e.x, -to_e.z)
			if e is ShieldedBoneguard and not e.shield_broken_guard and d < 2.2:
				if p.is_on_floor():
					p.do_jump_press()
				elif p.velocity.y < -0.5:
					p.do_plunge_press()
			elif frame % 24 == 0 and d < 2.6:
				p.do_attack_press()
		else:
			# Follow the S-curve waypoints; jump when a terrace step stalls us.
			last_tgt_d = 999.0
			stuck_frames = 0
			if wp_idx < PATH.size():
				var wp: Vector3 = PATH[wp_idx]
				var to_wp: Vector3 = wp - p.global_position
				var d_wp: float = Vector2(to_wp.x, to_wp.z).length()
				if d_wp < 1.8:
					wp_idx += 1
					wp_stuck = 0
					last_wp_d = 999.0
				else:
					p.set_move(to_input(rig, to_wp, 1.0))
					if d_wp < last_wp_d - 0.02:
						wp_stuck = 0
					else:
						wp_stuck += 1
					last_wp_d = d_wp
					if wp_stuck > 40 and p.is_on_floor():
						p.do_jump_press()
						wp_stuck = 0
			else:
				p.set_move(Vector2.ZERO)
		# Boss shockwave rings: jump as the band reaches the player.
		for child in stage.get_children():
			var mr = child.get("max_radius")
			if mr != null and child is Node3D:
				var dc: float = Vector2(p.global_position.x - child.global_position.x, p.global_position.z - child.global_position.z).length()
				if absf(dc - float(child.get("radius"))) < 1.2 and p.is_on_floor():
					p.do_jump_press()
		# Gap handling: airborne and falling -> jump (then double jump).
		if not p.is_on_floor() and p.velocity.y < 0.5:
			if air_jumps == 0 and p.velocity.y < -0.15:
				p.do_jump_press()
				air_jumps = 1
			elif air_jumps == 1 and p.velocity.y < -2.2:
				p.do_jump_press()
				air_jumps = 2
		if p.is_on_floor():
			air_jumps = 0
		if frame % 1200 == 0:
			print("t=", frame / 60, "s wp=", wp_idx, "/", PATH.size(), " pos=", snappedf(p.global_position.x, 0.1), ",", snappedf(p.global_position.z, 0.1), " tier=", p.armor.tier, " kills=", kills, " deaths=", deaths, " banked=", p.banked_gold, " warden_hp=", warden.hp if is_instance_valid(warden) else -1)
	print("BOT RESULT cleared=", cleared, " frames=", frame, " wp=", wp_idx, "/", PATH.size(), " kills=", kills, " deaths=", deaths, " tier=", p.armor.tier, " banked=", p.banked_gold, " spirits=", p.spirits, " warden_hp=", warden.hp if is_instance_valid(warden) else -1)
	quit(0)
