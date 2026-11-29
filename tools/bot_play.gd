extends SceneTree
## Bot playthrough of Stage 1 using ONLY the player's public API
## (set_move / do_jump_press / do_attack_press / do_plunge_press /
## try_trigger_grim) — the same calls PlayerInput makes from real input.
## Player-like tactics: kill spitters first, plunge shielded boneguards,
## jump boss shockwave rings, stay near the path center (z=0).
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
	p.died.connect(func() -> void: deaths += 1)
	var warden = stage.get_node("Warden")
	var cleared: bool = false
	warden.boss_died.connect(func() -> void: cleared = true)
	last_enemy_count = get_nodes_in_group("enemies").size()
	for i in 30:
		await physics_frame
	while frame < 12600 and not cleared and deaths < 8:
		frame += 1
		await physics_frame
		var enemies: Array = get_nodes_in_group("enemies")
		if enemies.size() < last_enemy_count:
			kills += last_enemy_count - enemies.size()
		last_enemy_count = enemies.size()
		max_x = maxf(max_x, p.global_position.x)
		# Target: a spitter within 15 m, else the nearest enemy within 11 m.
		var tgt = _nearest(enemies, p, true)
		if tgt[0] == null or tgt[1] > 15.0:
			tgt = _nearest(enemies, p, false)
			if tgt[1] > 11.0:
				tgt = [null, 999.0]
		if tgt[0] != null:
			var e = tgt[0]
			var d: float = tgt[1]
			var to_e: Vector3 = e.global_position - p.global_position
			if p.grim_gauge >= p.cfg.grim_max:
				p.try_trigger_grim()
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
			# Run east, recentering on the path (z -> 0).
			last_tgt_d = 999.0
			stuck_frames = 0
			p.set_move(to_input(rig, Vector3(1, 0, clampf(-p.global_position.z * 0.3, -0.6, 0.6)), 1.0))
		# Boss shockwave rings: jump as the band reaches the player.
		for child in stage.get_children():
			var mr = child.get("max_radius")
			if mr != null and child is Node3D:
				var dc: float = Vector2(p.global_position.x - child.global_position.x, p.global_position.z - child.global_position.z).length()
				if absf(dc - float(child.get("radius"))) < 1.2 and p.is_on_floor():
					p.do_jump_press()
		# Gap handling: airborne and falling -> jump (then double jump).
		if not p.is_on_floor() and p.velocity.y < 0.5:
			if air_jumps == 0 and p.velocity.y < -1.0:
				p.do_jump_press()
				air_jumps = 1
			elif air_jumps == 1 and p.velocity.y < -3.5:
				p.do_jump_press()
				air_jumps = 2
		if p.is_on_floor():
			air_jumps = 0
		if frame % 1200 == 0:
			print("t=", frame / 60, "s x=", snappedf(p.global_position.x, 0.1), " tier=", p.armor.tier, " kills=", kills, " deaths=", deaths, " banked=", p.banked_gold, " warden_hp=", warden.hp if is_instance_valid(warden) else -1)
	print("BOT RESULT cleared=", cleared, " frames=", frame, " max_x=", snappedf(max_x, 1), " kills=", kills, " deaths=", deaths, " tier=", p.armor.tier, " banked=", p.banked_gold, " spirits=", p.spirits, " warden_hp=", warden.hp if is_instance_valid(warden) else -1)
	quit(0)
