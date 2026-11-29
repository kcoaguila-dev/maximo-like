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

	# --- Poise: early windup interrupts; a committed swing (>= 45%) holds
	# against light hits, but heavy / plunge hits still cancel it ---
	var skel_w = gym.get_node("Skeleton")
	skel_w.windup = 0.1  # < 45% of the 0.42 s telegraph: interruptible
	skel_w.take_hit(5, skel_w.global_position + Vector3(1, 0, 0))
	check(skel_w.windup == -1.0, "light hit cancels an early windup")
	skel_w.windup = 0.3  # >= 45%: the swing is committed
	var hp_committed: int = skel_w.hp
	skel_w.take_hit(5, skel_w.global_position + Vector3(1, 0, 0))
	check(skel_w.windup >= 0.0 and skel_w.hp == hp_committed - 5, "committed swing: light hit damages but does NOT cancel windup (poise)")
	skel_w.take_hit(5, skel_w.global_position + Vector3(1, 0, 0), {"heavy": true})
	check(skel_w.windup == -1.0, "heavy hit cancels a committed windup")
	skel_w.windup = 0.3
	skel_w.take_hit(5, skel_w.global_position + Vector3(1, 0, 0), {"plunge": true})
	check(skel_w.windup == -1.0, "plunge cancels a committed windup")
	skel_w.hp = skel_w.hp_max  # restore for the combo segment below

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
	check(swings == 4, "skeleton survives the 3-hit combo at 1 HP; the 4th hit kills")
	check(p.throw_charges > 0.0, "kill earns throw charge")
	check(p.spirits > 0 and p.unbanked_gold > 0, "kill pays spirits and gold (boxers/silver rates)")

	# --- Guard blocks frontal damage, shield durability drops ---
	p.do_guard(true)
	for i in 6:
		await physics_frame
	check(p.fsm.current_name == "guard", "guard state entered")
	face(p, p.global_position + Vector3(5, 0, 0))
	p.guard_age = 0.5  # outside the parry window: this is the plain block path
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
	var charges_before: float = p.throw_charges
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
	# Regression (hitstop bug): the bounce velocity must survive hitstop.
	var y_at_hit: float = p.global_position.y
	for i in 8:
		await physics_frame
	check(p.global_position.y > y_at_hit + 0.15, "hitstop preserves plunge bounce velocity (player rises)")
	check(p.throw_charges > charges_before, "plunge bounce earns throw charge")

	# --- Enemy telegraph: windup swells scale + emissive tint ---
	p.invuln_left = 5.0  # isolate the driver from the boneguard's strike
	guard_e.cooldown = 0.0
	guard_e.windup = -1.0
	p.global_position = guard_e.global_position + Vector3(-1.6, 0.1, 0)
	p.velocity = Vector3.ZERO
	var saw_windup: bool = false
	for i in 90:
		await physics_frame
		if guard_e.windup >= 0.0:
			saw_windup = true
			break
	check(saw_windup, "boneguard enters windup near player")
	for i in 12:
		await physics_frame
	check(guard_e.scale.x > 1.02, "telegraph swells enemy scale during windup")
	check(guard_e.get_node("Body").material_override.emission_enabled, "telegraph tints enemy emissive during windup")
	p.invuln_left = 0.0

	# --- Post-hit i-frames outlast the hurt stun (regression) ---
	p.global_position = Vector3(-8, 0.3, 0)
	p.velocity = Vector3.ZERO
	for i in 20:
		await physics_frame
	p.armor.tier = 2  # SILVER
	p.hurt_left = 0.0
	p.invuln_left = 0.0
	check(p.take_damage(1, p.global_position + Vector3(5, 0, 0)) == "hurt", "i-frame setup hit lands")
	for i in 24:  # 0.4s: hurt stun (0.28s) over, invuln (1.2s) still active
		await physics_frame
	check(p.hurt_left <= 0.0 and p.invuln_left > 0.0, "invuln outlasts hurt stun")
	var tier_if: int = p.armor.tier
	check(p.take_damage(1, p.global_position + Vector3(5, 0, 0)) == "immune" and p.armor.tier == tier_if, "second hit immune during post-hit invuln")
	for i in 60:  # ~1.4s total since the hit: invuln has elapsed
		await physics_frame
	check(p.invuln_left <= 0.0, "invuln expires after post_hit_invuln_seconds")
	p.armor.tier = 3  # GOLD, so the confirming hit reads "hurt", not "dead"
	check(p.take_damage(1, p.global_position + Vector3(5, 0, 0)) == "hurt", "hits land again after invuln expires")
	for i in 20:
		await physics_frame

	# --- Shield Boomerang (pivot): distant hit, shield crack, broken block ---
	var skel_scene_b: PackedScene = load("res://src/entities/enemies/crypt_skeleton.tscn")
	var skel_far = skel_scene_b.instantiate()
	gym.add_child(skel_far)
	skel_far.global_position = Vector3(0, 0.2, -4)
	p.global_position = Vector3(-6, 0.2, -4)
	p.velocity = Vector3.ZERO
	p.invuln_left = 5.0
	face(p, skel_far.global_position)
	p.throw_charges = 2.0
	p.throw_charges_changed.emit(2.0, 3)
	await physics_frame
	check(gym.get_node("HUD/Label").text.contains("THROW 2/3"), "HUD shows throw charges")
	check(p.try_throw_shield(), "throw spends a charge and launches")
	check(p.throw_charges == 1.0, "throw consumes exactly 1.0 charge")
	for i in 70:
		await physics_frame
		if skel_far.hp < skel_far.hp_max:
			break
	check(skel_far.hp == skel_far.hp_max - p.cfg.throw_damage, "boomerang hits a distant enemy for throw_damage")
	var guard_t = gym.get_node("Boneguard")
	guard_t.shield_broken_guard = false
	guard_t.shield_durability = 30.0
	guard_t.cooldown = 999.0
	p.global_position = guard_t.global_position + Vector3(-5, 0.1, 0)
	p.velocity = Vector3.ZERO
	face(p, guard_t.global_position)
	p.throw_charges = 1.0
	check(p.try_throw_shield(), "second throw launches")
	for i in 70:
		await physics_frame
		if guard_t.shield_durability < 30.0:
			break
	check(guard_t.shield_durability == 30.0 - p.cfg.throw_damage, "boomerang heavy hit cracks boneguard shield")
	p.shield_broken = true
	p.throw_charges = 1.0
	check(not p.try_throw_shield() and p.throw_charges == 1.0, "broken shield cannot be thrown")
	p.repair_shield()

	# --- Pogo chain: consecutive bounces escalate, landing resets ---
	p.armor.tier = 2  # SILVER (no gold shockwave interference)
	var tank1 = skel_scene_b.instantiate()
	var tank2 = skel_scene_b.instantiate()
	gym.add_child(tank1)
	gym.add_child(tank2)
	tank1.global_position = Vector3(8, 0.2, 3)
	tank2.global_position = Vector3(8, 0.2, -3)
	tank1.hp = 200
	tank2.hp = 200
	await physics_frame
	p.global_position = tank1.global_position + Vector3(0, 2.0, 0)
	p.velocity = Vector3.ZERO
	check(p.plunge_strike(), "pogo bounce 1 connects")
	check(tank1.hp == 200 - p.cfg.plunge_damage and p.pogo_chain == 1, "pogo chain 1 deals 1.0x")
	p.global_position = tank2.global_position + Vector3(0, 2.0, 0)
	p.velocity = Vector3.ZERO
	check(p.plunge_strike(), "pogo bounce 2 connects")
	check(tank2.hp == 200 - int(round(p.cfg.plunge_damage * 1.5)) and p.pogo_chain == 2, "pogo chain 2 deals 1.5x")
	p.land()
	check(p.pogo_chain == 0, "landing resets the pogo chain")

	# --- Spirit auto-reforge through the controller ---
	p.armor.tier = 1  # BOXERS
	p.spirits = 0
	p.add_spirits(40)
	check(p.armor.tier == 2 and p.spirits == 0, "40 spirits in boxers auto-reforge to silver")
	p.armor.tier = 1
	p.spirits = 0
	p.add_spirits(int(round(20 * p.armor.spirit_multiplier(p.cfg))))  # one 20-spirit kill at the 2x boxers rate
	check(p.armor.tier == 2 and p.spirits == 0, "boxers 2x spirit rate accelerates the reforge")

	# --- Gold Flame Finisher: hit 3 = 14 + 4 at extended range ---
	var guard_f = gym.get_node("Boneguard")
	guard_f.shield_broken_guard = true  # isolate damage math from the shield
	p.armor.tier = 3  # GOLD
	p.combo_step = 2
	p.global_position = guard_f.global_position + Vector3(-2.4, 0.1, 0)  # beyond the normal 2.0 range
	p.velocity = Vector3.ZERO
	var d3: Vector3 = guard_f.global_position - p.global_position
	p.get_node("BodyPivot").rotation.y = atan2(-d3.x, -d3.z)
	var ghp_f: int = guard_f.hp
	p.perform_swing_hit()
	check(guard_f.hp == ghp_f - 18, "gold finisher deals 14+4=18 at extended range")

	# --- Gold Sunfire Plunge: shockwave hits a second enemy, no double-hit ---
	var skel_scene: PackedScene = load("res://src/entities/enemies/crypt_skeleton.tscn")
	var sk_a = skel_scene.instantiate()
	var sk_b = skel_scene.instantiate()
	gym.add_child(sk_a)
	gym.add_child(sk_b)
	sk_a.global_position = Vector3(0, 0.2, 6)
	sk_b.global_position = Vector3(1.8, 0.2, 6)
	sk_a.hp = 100  # tank: survives the direct plunge so double-hits are visible
	await physics_frame
	p.global_position = sk_a.global_position + Vector3(0, 2.0, 0)
	p.velocity = Vector3.ZERO
	check(p.plunge_strike(), "gold plunge strikes primary target")
	check(sk_a.hp == 100 - p.cfg.plunge_damage, "shockwave does not double-hit the plunge target")
	check(sk_b.hp == sk_b.hp_max - p.cfg.gold_plunge_shockwave_damage, "shockwave hits second enemy in radius")

	# --- Diegetic damage: damaged(low_hp) signal + wound tint, no HP bar ---
	var skel_d = load("res://src/entities/enemies/crypt_skeleton.tscn").instantiate()
	root.add_child(skel_d)
	skel_d.global_position = p.global_position + Vector3(6, 0.5, 6)
	await physics_frame
	await physics_frame
	var dmg_flags: Array = []
	skel_d.damaged.connect(func(low: bool) -> void: dmg_flags.append(low))
	var body_mat: StandardMaterial3D = skel_d.get_node("Ribs").material_override
	var r_fresh: float = body_mat.albedo_color.r
	skel_d.take_hit(10, p.global_position)  # 35 -> 25 (above half)
	skel_d.take_hit(10, p.global_position)  # 25 -> 15 (<= 50%: wounded)
	check(dmg_flags == [false, true], "damaged(low_hp) fires false above half HP, true at <= 50%")
	for i in 10:
		await physics_frame
	check(body_mat.albedo_color.r < r_fresh * 0.7, "wound darkens enemy albedo at <= 50% HP (diegetic tell)")

	# --- Boneguard: breaking the shield hides the shield mesh ---
	var guard_d = load("res://src/entities/enemies/shielded_boneguard.tscn").instantiate()
	root.add_child(guard_d)
	guard_d.global_position = p.global_position + Vector3(-6, 0.5, 6)
	await physics_frame
	await physics_frame
	var front: Vector3 = guard_d.global_position + Vector3(0, 0, -2)
	guard_d.take_hit(14, front, {"heavy": true})
	check(not guard_d.shield_broken_guard and guard_d.get_node("BigShield").visible, "shield mesh stays while durability holds")
	guard_d.take_hit(14, front, {"heavy": true})
	check(guard_d.shield_broken_guard and not guard_d.get_node("BigShield").visible, "shield mesh hides the moment the guard shield breaks")

	# --- Timed Shield Parry: early block parries, late block is normal ---
	var skel_p = load("res://src/entities/enemies/crypt_skeleton.tscn").instantiate()
	gym.add_child(skel_p)
	for e in get_nodes_in_group("enemies"):
		if e != skel_p:
			e.global_position = Vector3(30, 0, 30)  # clear the stage
	p.global_position = Vector3(0, 0.3, 2)
	p.velocity = Vector3.ZERO
	skel_p.global_position = Vector3(1.5, 0.3, 2)
	skel_p.cooldown = 999.0
	skel_p.windup = -1.0
	for i in 12:
		await physics_frame
	p.repair_shield()
	p.throw_charges = 1.0
	p.hurt_left = 0.0
	p.invuln_left = 0.0
	p.do_guard(true)
	for i in 8:
		await physics_frame
	check(p.fsm.current_name == "guard", "guard state entered for the parry test")
	face(p, skel_p.global_position)
	var dur_full: float = p.shield_durability
	p.guard_age = 0.05  # inside the 0.20 s parry window
	var res_p: String = p.take_damage(1, skel_p.global_position)
	check(res_p == "parried", "blocking inside the parry window returns 'parried'")
	check(p.shield_durability == dur_full, "parry costs no shield durability")
	check(p.throw_charges == 1.5, "parry awards +0.5 boomerang charge")
	check(skel_p.stagger >= 1.0, "parry staggers the attacker (parry_stagger_seconds)")
	p.guard_age = 0.5  # outside the window: a normal block
	var res_b: String = p.take_damage(1, skel_p.global_position)
	check(res_b == "blocked" and p.shield_durability < dur_full, "late block is a normal block and costs durability")
	p.do_guard(false)

	print("---")
	print(total, " checks, ", failures, " failures")
	if failures == 0:
		print("COMBAT PASSED")
		quit(0)
	else:
		print("COMBAT FAILED")
		quit(1)
