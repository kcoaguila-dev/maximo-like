extends SceneTree
## Phase 2 integration: real combat in the greybox gym.
## godot --headless --path . --script res://tests/run_combat.gd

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

func face(p, target_pos: Vector3) -> void:
	var d: Vector3 = target_pos - p.global_position
	p.get_node("BodyPivot").rotation.y = atan2(-d.x, -d.z)

func swing_until(p, frames: int) -> void:
	p.do_attack_press()
	for i in frames:
		await physics_frame

func _run() -> void:
	var gym: Node = load("res://src/world/stages/greybox_gym.tscn").instantiate()
	root.add_child(gym)
	var p = gym.get_node("Player")
	p.input_locked_for_test = true
	var skel = gym.get_node("Skeleton")
	var guard_e = gym.get_node("Boneguard")
	for i in 40:
		await physics_frame
	check(p.is_on_floor() and is_instance_valid(skel), "combat sandbox loaded")

	# --- Melee combo kills the skeleton, rewards Grim + spirits + gold ---
	p.global_position = skel.global_position + Vector3(-1.3, 0.1, 0)
	face(p, skel.global_position)
	for i in 20:
		await physics_frame
	var swings: int = 0
	while is_instance_valid(skel) and skel.hp > 0 and swings < 12:
		# Driver closes distance before each swing, like a player would.
		skel.cooldown = 5.0
		skel.windup = -1.0
		p.hurt_left = 0.0
		p.global_position = skel.global_position + Vector3(-1.3, 0.1, 0)
		p.velocity = Vector3.ZERO
		face(p, skel.global_position)
		await swing_until(p, 26)
		swings += 1
	check(not is_instance_valid(skel) or skel.hp <= 0, "combo kills crypt skeleton")
	check(p.grim_gauge > 0.0, "kill fills Grim gauge")
	check(p.spirits > 0 and p.unbanked_gold > 0, "kill pays spirits and gold (boxers/silver rates)")

	# --- Guard blocks frontal damage, shield durability drops ---
	p.do_guard(true)
	for i in 6:
		await physics_frame
	check(p.fsm.current_name == "guard", "guard state entered")
	face(p, p.global_position + Vector3(5, 0, 0))
	var tier_before: int = p.armor.tier
	var res: String = p.take_damage(1, p.global_position + Vector3(5, 0, 0))
	check(res == "blocked" and p.armor.tier == tier_before, "frontal hit blocked by shield")
	check(p.shield_durability < p.cfg.shield_max_durability, "block costs shield durability")
	p.do_guard(false)
	for i in 6:
		await physics_frame

	# --- Unguarded hit strips one armor tier ---
	p.hurt_left = 0.0
	var res2: String = p.take_damage(1, p.global_position + Vector3(5, 0, 0))
	check(res2 == "hurt" and p.armor.tier == tier_before - 1, "unguarded hit strips armor tier")
	for i in 30:
		await physics_frame

	# --- Boneguard: frontal sword hit blocked, plunge bypasses ---
	guard_e.cooldown = 5.0
	guard_e.windup = -1.0
	p.hurt_left = 0.0
	p.global_position = guard_e.global_position + Vector3(-1.3, 0.1, 0)
	p.velocity = Vector3.ZERO
	guard_e.look_at(Vector3(p.global_position.x, guard_e.global_position.y, p.global_position.z), Vector3.UP)
	face(p, guard_e.global_position)
	for i in 10:
		await physics_frame
	var ghp: int = guard_e.hp
	await swing_until(p, 26)
	check(guard_e.hp == ghp, "boneguard shield blocks frontal sword hit")
	# Plunge from above
	var grim_before: float = p.grim_gauge
	guard_e.cooldown = 5.0
	guard_e.windup = -1.0
	p.hurt_left = 0.0
	p.global_position = guard_e.global_position + Vector3(0, 3.0, 0)
	p.velocity = Vector3.ZERO
	p.do_jump_press()
	await physics_frame
	p.do_plunge_press()
	var bounced: bool = false
	for i in 90:
		await physics_frame
		if guard_e.hp < ghp:
			bounced = true
			break
	check(bounced, "plunge bypasses boneguard shield and damages it")
	check(p.grim_gauge > grim_before, "plunge bounce grants Grim")

	# --- Grim mode: invulnerable while active ---
	p.grim_gauge = p.cfg.grim_max
	check(p.try_trigger_grim(), "grim triggers at full gauge")
	var tier_g: int = p.armor.tier
	p.hurt_left = 0.0
	check(p.take_damage(1, p.global_position + Vector3(5, 0, 0)) == "immune" and p.armor.tier == tier_g, "grim mode is invulnerable")

	print("---")
	print(total, " checks, ", failures, " failures")
	if failures == 0:
		print("COMBAT PASSED")
		quit(0)
	else:
		print("COMBAT FAILED")
		quit(1)
