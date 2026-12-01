extends SceneTree
## Bot playthrough of Stage 1 using ONLY the player's public API
## (set_move / do_jump_press / do_attack_press), the same hooks a
## gamepad would reach through PlayerInput. Logs progress honestly:
## kills, deaths, max x reached, shrines banked, boss/clear state.

var frame: int = 0
var kills: int = 0
var deaths: int = 0
var max_x: float = -999.0
var air_jumps: int = 0
var last_enemy_count: int = 0
var fight_frames: int = 0

func _initialize() -> void:
	_run.call_deferred()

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
	var last_tier: int = 2
	var last_y: float = 0.0
	for i in 30:
		await physics_frame
	while frame < 7200 and not cleared and deaths < 3:
		frame += 1
		await physics_frame
		var enemies: Array = get_nodes_in_group("enemies")
		if enemies.size() < last_enemy_count:
			kills += last_enemy_count - enemies.size()
		last_enemy_count = enemies.size()
		max_x = maxf(max_x, p.global_position.x)
		if p.armor.tier < last_tier:
			var nd: float = 999.0
			var nn: String = "none"
			for e in get_nodes_in_group("enemies"):
				var dd: float = p.global_position.distance_to(e.global_position)
				if dd < nd:
					nd = dd
					nn = e.name
			print("HIT t=", frame / 60, "s tier ", last_tier, "->", p.armor.tier, " at x=", snappedf(p.global_position.x, 0.1), " y=", snappedf(p.global_position.y, 0.1), " nearest=", nn, " d=", snappedf(nd, 0.1), " state=", p.fsm.current_name)
		last_tier = p.armor.tier
		if p.global_position.y < -3.0 and last_y >= -3.0:
			print("FALL t=", frame / 60, "s at x=", snappedf(p.global_position.x, 0.1), " y=", snappedf(p.global_position.y, 0.1))
		last_y = p.global_position.y
		# Fight the nearest living enemy when close.
		var near = null
		var near_d: float = 2.4
		for e in enemies:
			var d: float = p.global_position.distance_to(e.global_position)
			if d < near_d:
				near_d = d
				near = e
		if near != null:
			if p.shield_durability > 0.0 and not p.shield_broken:
				p.try_throw_shield()
			fight_frames += 1
			var to_e: Vector3 = near.global_position - p.global_position
			p.set_move(Vector2(to_e.x, to_e.z).normalized() * 0.4 if near_d > 1.6 else Vector2.ZERO)
			p.get_node("BodyPivot").rotation.y = atan2(-to_e.x, -to_e.z)
			if frame % 24 == 0:
				p.do_attack_press()
			if fight_frames > 60 * 12:
				fight_frames = 0  # give up and push on
				near = null
		else:
			fight_frames = 0
			p.set_move(Vector2(0, -1))  # forward = east with this rig yaw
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
