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
	var yaw: float = atan2(-d.x, -d.z)
	p.get_node("BodyPivot").rotation.y = yaw
	# The camera looks where the knight faces: swing-start
	# facing falls back to the camera when no direction is
	# held, so the harness must keep the two in step.
	p.rig.yaw = yaw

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

	# --- Mantle vs perimeter: a boundary wall is never a ledge ---
	var rig_dir: Vector3 = p.global_position - skel.global_position
	rig_dir.y = 0.0
	rig_dir = rig_dir.normalized()
	var wall_body := StaticBody3D.new()
	var wall_col := CollisionShape3D.new()
	var wall_box := BoxShape3D.new()
	wall_box.size = Vector3(2.2, 1.0, 1.0)
	wall_col.shape = wall_box
	wall_col.position = Vector3(0, 0.5, 0)
	wall_body.add_child(wall_col)
	gym.add_child(wall_body)
	wall_body.global_position = p.global_position + rig_dir * 1.2
	face(p, wall_body.global_position)
	for i in 4:
		await physics_frame
	p.get_node("BodyPivot/MantleLow").force_raycast_update()
	p.get_node("BodyPivot/MantleHigh").force_raycast_update()
	p.get_node("BodyPivot/MantleTop").force_raycast_update()
	check(p.try_mantle(), "mantle works on an ordinary 1 m ledge (control)")
	p.global_position = wall_body.global_position - rig_dir * 1.2 + Vector3(0, 0.1, 0)
	p.velocity = Vector3.ZERO
	for i in 10:
		await physics_frame
	wall_body.add_to_group("perimeter_wall")
	face(p, wall_body.global_position)
	for i in 4:
		await physics_frame
	p.get_node("BodyPivot/MantleLow").force_raycast_update()
	p.get_node("BodyPivot/MantleHigh").force_raycast_update()
	p.get_node("BodyPivot/MantleTop").force_raycast_update()
	var mantle_y: float = p.global_position.y
	check(not p.try_mantle() and absf(p.global_position.y - mantle_y) < 0.05, "try_mantle refuses a perimeter_wall ledge")
	wall_body.queue_free()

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
	p.shield_durability = 10.0  # spent bar: the kill must feed it back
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
	check(swings == 3, "skeleton pops cleanly on the 3rd combo hit (24 HP)")
	check(p.shield_durability == 10.0 + p.cfg.shield_kill_restore, "kill restores shield durability (+4)")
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
	# No auto-regeneration (Kazuo, 2026-11-30 23:29): durability
	# lost to a block is still lost seconds later - only a shrine
	# repairs the shield.
	var dur_after_block: float = p.shield_durability
	p.shield_time_since_hit = 99.0
	for i in 90:
		await physics_frame
	check(p.shield_durability == dur_after_block, "shield durability never regenerates on its own")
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
	var dur_before_bounce: float = p.shield_durability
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
	check(p.shield_durability == dur_before_bounce, "plunge bounce alone restores nothing (only kills and parries feed the shield)")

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
	check(absf(guard_e.scale.x - 1.0) < 0.001, "telegraph keeps body scale (glint only, no swell)")
	check(guard_e.get_node("Visual/Rig/Skeleton3D/Skeleton_Warrior_Body").material_override.emission_enabled, "telegraph tints enemy emissive during windup")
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
	p.repair_shield()
	await physics_frame
	check(gym.get_node("HUD/Label").text.contains("SHIELD 30"), "HUD shows full shield durability")
	check(p.try_throw_shield(), "throw spends durability and launches")
	check(p.shield_durability == p.cfg.shield_max_durability - p.cfg.shield_throw_cost, "throw consumes exactly shield_throw_cost durability")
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
	check(p.try_throw_shield(), "second throw launches")
	for i in 70:
		await physics_frame
		if guard_t.shield_durability < 30.0:
			break
	check(guard_t.shield_durability == 30.0 - p.cfg.throw_damage, "boomerang heavy hit cracks boneguard shield")
	p.shield_broken = true
	var dur_broken: float = p.shield_durability
	check(not p.try_throw_shield() and p.shield_durability == dur_broken, "broken shield cannot be thrown")
	p.repair_shield()
	# Unified durability: a throw that empties the bar breaks
	# the shield, and the returned disc does not re-arm it.
	p.shield_durability = p.cfg.shield_throw_cost
	check(p.try_throw_shield(), "throw at one-throw durability still launches")
	check(p.shield_broken and p.shield_durability == 0.0, "throw that empties the bar breaks the shield")
	check(not p.try_throw_shield(), "broken shield cannot be thrown again")
	for i in 300:
		await physics_frame
		if not p.shield_in_flight:
			break
	check(not p.get_node("BodyPivot/Visual/ShieldMesh").visible, "broken shield stays off the arm when the disc returns")
	p.repair_shield()
	check(p.get_node("BodyPivot/Visual/ShieldMesh").visible, "shrine repair restores the shield mesh")

	# --- Respawn race (2026-12-01 audit): dying with a broken
	# shield must not re-arm the ShieldMesh, and the dead life's
	# disc must not clear the new life's throw bookkeeping ---
	var pre_death_pos: Vector3 = p.global_position
	p.repair_shield()
	p.shield_durability = p.cfg.shield_throw_cost
	check(p.try_throw_shield(), "respawn race: pre-death throw launches")
	check(p.shield_broken and p.shield_in_flight, "respawn race: disc out, shield broken by the throw")
	PlayerCombat.respawn(p)
	check(p.shield_broken, "respawn does not repair a broken shield (shrine-only)")
	check(not p.get_node("BodyPivot/Visual/ShieldMesh").visible, "respawn with a broken shield keeps ShieldMesh hidden")
	check(not p.shield_in_flight and p.shield_discs_out == 0, "respawn clears the old life's disc state")
	p.global_position = pre_death_pos
	p.velocity = Vector3.ZERO
	p.repair_shield()
	check(p.try_throw_shield(), "respawn race: the new life throws again")
	for i in 10:
		await physics_frame
	check(p.shield_in_flight and p.shield_discs_out == 1, "stale disc exit does not clear the new life's throw")
	for i in 300:
		await physics_frame
		if not p.shield_in_flight:
			break
	check(not p.shield_in_flight, "respawn race: the new life's disc comes home")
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

	# --- Spirits charge the Soul Weapon, never armor (Part 1) ---
	# REWRITTEN: this segment used to assert the spirit
	# auto-reforge (40 spirits -> SILVER). Kazuo's no-auto-heal
	# rule removes it: gains bank as soul charges, tier unmoved.
	p.armor.tier = 1  # BOXERS
	p.spirits = 0
	p.add_spirits(40)
	check(p.armor.tier == 1 and p.spirits == 40 and p.soul_charges() == 2,
			"spirits bank as soul charges (40 = 2 charges), armor untouched")
	p.add_spirits(100)
	check(p.spirits == 60 and p.soul_charges() == 3, "spirit pool caps at a full gauge (3 charges)")
	# Ember 2x charge rate through the real kill path: a
	# 10-spirit kill at BOXERS banks 20 (a full charge); the
	# same kill at SILVER banks 10 (no charge yet).
	var SoulSkelScene = load("res://src/entities/enemies/crypt_skeleton.tscn")
	for tier_case in [1, 2]:
		var ss = SoulSkelScene.instantiate()
		root.add_child(ss)
		ss.global_position = p.global_position + Vector3(1.3, 0.1, 0)
		ss.hp = 10
		ss.spirit_value = 10
		ss.move_speed = 0.0
		ss.cooldown = 999.0
		await physics_frame
		p.armor.tier = tier_case
		p.spirits = 0
		p.combo_step = 0
		face(p, ss.global_position)
		p.perform_swing_hit()
		check(ss.hp <= 0, "soul-rate dummy dies to one swing (tier case %d)" % tier_case)
		if tier_case == 1:
			check(p.spirits == 20 and p.soul_charges() == 1, "ember 2x: a 10-spirit kill banks a full charge")
		else:
			check(p.spirits == 10 and p.soul_charges() == 0, "silver 1x: the same kill banks half a charge")
		ss.queue_free()

	# --- Soul Weapon: committed draw, charge-fed swings (Part 1) ---
	var sd = SoulSkelScene.instantiate()
	root.add_child(sd)
	sd.hp = 500
	sd.move_speed = 0.0
	sd.cooldown = 999.0
	# The pogo segment leaves the knight mid-bounce above two live tanks;
	# clear them out and settle on open floor before the draw checks.
	tank1.queue_free()
	tank2.queue_free()
	p.global_position = Vector3(3, 0.3, 6)
	p.velocity = Vector3.ZERO
	p.do_guard(false)
	for i in 120:
		await physics_frame
		if p.fsm.current_name == "locomotion" and p.is_on_floor():
			break
	p.armor.tier = 2  # SILVER
	p.invuln_left = 0.0
	# No charge, no draw.
	p.spirits = 10
	p.do_soul_weapon_press()
	check(p.fsm.current_name == "locomotion" and not p.soul_weapon_active, "soul draw refused below one charge")
	p.spirits = 60
	# The draw is committed and vulnerable: a hit lands and cancels it.
	p.do_soul_weapon_press()
	check(p.fsm.current_name == "draw_soul_weapon" and not p.soul_weapon_active, "draw begins, stance not yet raised")
	for i in 6:
		await physics_frame
	check(p.fsm.current_name == "draw_soul_weapon", "draw still running at 0.1 s (full 0.38 s commitment)")
	var draw_hit: String = p.take_damage(1, p.global_position + Vector3(1, 0, 0))
	check(draw_hit == "hurt" and p.armor.tier == 1 and not p.soul_weapon_active,
			"hit during draw: damage lands (no i-frames) and the draw cancels")
	for i in 30:
		await physics_frame
	p.invuln_left = 0.0
	p.armor.tier = 2
	# A clean draw completes into the stance.
	p.do_soul_weapon_press()
	for i in 30:
		await physics_frame
	check(p.soul_weapon_active and p.fsm.current_name == "locomotion", "clean draw completes: soul stance raised")
	# Three swings burn the full gauge, one charge each, then auto-sheath.
	var sd_hp: int = sd.hp
	for swing_i in 3:
		sd.global_position = p.global_position + Vector3(1.6, 0.1, 0)
		sd.velocity = Vector3.ZERO
		face(p, sd.global_position)
		p.do_attack_press()
		# 60 frames: the soul swing rides the heavy chop's timing,
		# which grew to a committed 0.85 s in the 2026-12-01
		# rebalance — the old 36-frame budget cut each swing off
		# before it resolved.
		for i in 60:
			await physics_frame
		check(p.spirits == 60 - 20 * (swing_i + 1), "soul swing %d consumes exactly one charge" % (swing_i + 1))
	# Hitstop stretches the last swing's tail past the loop's
	# frame budget; let it fully land before judging the sheath.
	for i in 24:
		await physics_frame
	check(sd.hp < sd_hp - 3 * p.cfg.heavy_chop_damage, "soul swings out-damage the plain heavy chop (weapon multiplier)")
	check(not p.soul_weapon_active, "auto-sheath when the gauge runs dry")
	# Early sheath by toggle.
	p.spirits = 40
	p.do_soul_weapon_press()
	for i in 30:
		await physics_frame
	check(p.soul_weapon_active, "stance raised again for the early-sheath check")
	p.do_soul_weapon_press()
	check(not p.soul_weapon_active and p.spirits == 40, "toggle sheathes early, charges kept")
	sd.queue_free()

	# --- Gold Flame Finisher: hit 3 = 14 + 4 at extended range ---
	# REWRITTEN (attack-cycle pass): fresh sparring partner, placed
	# explicitly on FloorA. This segment used to borrow the gym's
	# Boneguard and teleport the player to wherever he happened to
	# be; with lunging strikes and recovery back-off he now roams
	# into earlier segments' fights, dies to ambient swings, and
	# his launched corpse falls out of the world - the player was
	# teleported into the void after him and void-died during the
	# plunge setup below (tier reset to Silver, shockwave lost).
	var guard_f = load("res://src/entities/enemies/shielded_boneguard.tscn").instantiate()
	gym.add_child(guard_f)
	guard_f.global_position = Vector3(-5.6, 0.1, 0)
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
	guard_f.queue_free()

	# --- Gold Sunfire Plunge: shockwave hits a second enemy, no double-hit ---
	# REWRITTEN (attack-cycle pass): leftover enemies are parked
	# first. Lunging strikes and recovery back-off make ambient
	# enemies roam, die and fall out of the world unpredictably;
	# the plunge math below must run in an empty arena.
	for e in get_nodes_in_group("enemies"):
		if is_instance_valid(e) and not e.dead:
			e.global_position = Vector3(30, 0, 30)
			e.cooldown = 999.0
			e.windup = -1.0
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
	var body_mat: StandardMaterial3D = skel_d.get_node("Visual/Rig/Skeleton3D/Skeleton_Minion_Body").material_override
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
	check(not guard_d.shield_broken_guard and guard_d.get_node("Visual/Rig/Skeleton3D/BigShield").visible, "shield mesh stays while durability holds")
	guard_d.take_hit(14, front, {"heavy": true})
	check(guard_d.shield_broken_guard and not guard_d.get_node("Visual/Rig/Skeleton3D/BigShield").visible, "shield mesh hides the moment the guard shield breaks")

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
	p.shield_durability = 20.0  # spent bar: the parry must feed it back
	p.hurt_left = 0.0
	p.invuln_left = 0.0
	# Phase A physical shield: the throw segment's second disc
	# may still be out, and guard is impossible until it lands.
	for i in 240:
		await physics_frame
		if not p.shield_in_flight:
			break
	p.do_guard(true)
	for i in 8:
		await physics_frame
	check(p.fsm.current_name == "guard", "guard state entered for the parry test")
	face(p, skel_p.global_position)
	var dur_full: float = p.shield_durability
	p.guard_age = 0.05  # inside the 0.20 s parry window
	var res_p: String = p.take_damage(1, skel_p.global_position)
	check(res_p == "parried", "blocking inside the parry window returns 'parried'")
	check(p.shield_durability == dur_full + p.cfg.shield_parry_restore, "parry costs nothing and restores +8 shield durability")
	check(skel_p.stagger >= 1.0, "parry staggers the attacker (parry_stagger_seconds)")
	p.guard_age = 0.5  # outside the window: a normal block
	var res_b: String = p.take_damage(1, skel_p.global_position)
	check(res_b == "blocked" and p.shield_durability < dur_full, "late block is a normal block and costs durability")
	p.do_guard(false)
	# A broken shield feeds on nothing: restores are for a whole
	# shield only - repairs stay shrine-only.
	p.shield_broken = true
	var dur_broken_parry: float = p.shield_durability
	p.restore_shield(p.cfg.shield_kill_restore)
	check(p.shield_durability == dur_broken_parry, "restore does nothing while the shield is broken")
	p.repair_shield()

	# --- Kinetic pass: heavy launch, combo impulses, dodge/spin, air slash ---
	# Heavy launch: a heavy hit sets the full launch velocity (non-boss).
	skel_p.hp = skel_p.hp_max
	skel_p.take_hit(14, skel_p.global_position + Vector3(-1, 0, 0), {"heavy": true})
	check(skel_p.velocity.y >= 3.4 and Vector2(skel_p.velocity.x, skel_p.velocity.z).length() >= 8.9, "heavy hit launches a skeleton (9.0 horizontal + 3.5 up)")
	skel_p.hp = skel_p.hp_max
	skel_p.velocity = Vector3.ZERO

	# Combo forward-step: Hit 1 steps in at 2.5 m/s, Hit 3 lunges at 5.2.
	p.global_position = Vector3(0, 0.3, 2)
	p.velocity = Vector3.ZERO
	face(p, skel_p.global_position)
	p.hurt_left = 0.0
	p.invuln_left = 0.0
	p.combo_step = 0
	p.combo_idle_time = 0.0
	for i in 20:
		await physics_frame
		if p.is_on_floor() and p.fsm.current_name == "locomotion":
			break
	p.velocity = Vector3.ZERO
	p.do_attack_press()
	var imp1: float = 0.0
	for i in 10:
		await physics_frame
		if p.fsm.current_name == "melee":
			imp1 = Vector2(p.velocity.x, p.velocity.z).length()
			break
	check(imp1 >= 2.2 and imp1 <= 2.9, "combo hit 1 applies the 2.5 m/s forward step")
	var imp3: float = 0.0
	for i in 160:
		p.velocity.x = 0.0
		p.velocity.z = 0.0
		p.do_attack_press()
		await physics_frame
		if p.combo_step == 2 and p.fsm.current_name == "melee":
			imp3 = Vector2(p.velocity.x, p.velocity.z).length()
			break
	check(imp3 >= 4.8, "combo hit 3 lunges at 5.2 m/s (stronger than hit 1)")
	for i in 30:
		await physics_frame
		if p.fsm.current_name == "locomotion":
			break

	# Dodge-roll: i-frames during the roll, buffered Attack -> Spin-Slash.
	var skel_s = load("res://src/entities/enemies/crypt_skeleton.tscn").instantiate()
	gym.add_child(skel_s)
	p.global_position = Vector3(0, 0.3, -2)
	p.velocity = Vector3.ZERO
	face(p, p.global_position + Vector3(5, 0, 0))
	skel_s.global_position = Vector3(2.2, 0.3, -0.9)
	skel_s.cooldown = 999.0
	skel_s.windup = -1.0
	p.hurt_left = 0.0
	p.invuln_left = 0.0
	for i in 10:
		await physics_frame
	p.do_dodge_press()
	var dodging: bool = false
	for i in 8:
		await physics_frame
		if p.fsm.current_name == "dodge":
			dodging = true
			break
	check(dodging, "do_dodge_press transitions into the dodge state")
	check(p.take_damage(1, p.global_position + Vector3(5, 0, 0)) == "immune", "dodge i-frames make take_damage return 'immune'")
	for i in 8:
		await physics_frame
	p.do_attack_press()
	var spun: bool = false
	for i in 30:
		await physics_frame
		if skel_s.hp < skel_s.hp_max:
			spun = true
			break
	check(spun and skel_s.hp == skel_s.hp_max - 14, "buffered attack exits the roll into a 360 spin-slash (14 dmg, any direction)")

	# Air slash: Attack while rising slashes once per jump.
	var skel_a = load("res://src/entities/enemies/crypt_skeleton.tscn").instantiate()
	gym.add_child(skel_a)
	for i in 20:
		await physics_frame
		if p.is_on_floor() and p.fsm.current_name == "locomotion":
			break
	face(p, p.global_position + Vector3(5, 0, 0))
	skel_a.global_position = p.global_position + Vector3(1.8, 0, 0)
	skel_a.cooldown = 999.0
	skel_a.windup = -1.0
	await physics_frame
	await physics_frame
	p.do_jump_press()
	for i in 8:
		await physics_frame
		if p.fsm.current_name == "aerial":
			break
	p.do_attack_press()
	var slashed: bool = false
	for i in 12:
		await physics_frame
		if skel_a.hp < skel_a.hp_max:
			slashed = true
			break
	check(slashed and skel_a.hp == skel_a.hp_max - 10, "attack while rising triggers the air slash (10 dmg)")
	check(p.air_slash_used, "air slash consumes the one-per-jump charge")
	var hp_air: int = skel_a.hp
	p.do_attack_press()
	for i in 4:
		await physics_frame
	check(skel_a.hp == hp_air, "second rising attack does NOT air-slash again")

	# --- Systemic sandbox: pendulum hazard, parry tennis, domino, brazier ---
	var skel_pend = load("res://src/entities/enemies/crypt_skeleton.tscn").instantiate()
	gym.add_child(skel_pend)
	skel_pend.global_position = Vector3(6, 0.3, 6)
	skel_pend.player = null
	var pend = load("res://src/world/prefabs/pendulum_axe.tscn").instantiate()
	gym.add_child(pend)
	pend.global_position = Vector3(6, 3.6, 6)
	var pend_kill: bool = false
	for i in 300:
		await physics_frame
		if not is_instance_valid(skel_pend) or skel_pend.dead:
			pend_kill = true
			break
	check(pend_kill, "pendulum blade kills a skeleton caught in its sweep (universal hazard)")
	pend.queue_free()

	# Test isolation: free-roaming enemies from earlier sections (gym
	# Skeleton/Boneguard, domino spawns) chase the player into the
	# (0, 2) lane and can body-block the reflected orb or interrupt the
	# crow-swoop parry below — both checks flaked on that interference.
	# Every earlier enemy section is complete; retire all strays here.
	for stray in get_nodes_in_group("enemies"):
		if is_instance_valid(stray):
			stray.queue_free()
	await physics_frame
	await physics_frame
	# Parry tennis: guard the orb inside the window, it flies back gold.
	var spit_t = load("res://src/entities/enemies/grave_spitter.tscn").instantiate()
	gym.add_child(spit_t)
	spit_t.global_position = Vector3(6, 0.3, 2)
	spit_t.cooldown = 999.0
	p.global_position = Vector3(0, 0.3, 2)
	p.velocity = Vector3.ZERO
	face(p, spit_t.global_position)
	p.hurt_left = 0.0
	p.invuln_left = 0.0
	p.shield_broken = false
	p.shield_durability = p.cfg.shield_max_durability
	for i in 12:
		await physics_frame
	var orb = load("res://src/entities/enemies/spitter_projectile.tscn").instantiate()
	gym.add_child(orb)
	orb.launch(Vector3(6, 1.6, 2), Vector3(0, 1.1, 2), 0.55, 22.0)
	p.do_guard(true)
	var reflected_seen: bool = false
	for i in 90:
		await physics_frame
		if p.fsm.current_name == "guard":
			p.guard_age = 0.05
		if is_instance_valid(orb) and orb.reflected:
			reflected_seen = true
			break
		if not is_instance_valid(orb):
			break
	check(reflected_seen, "parrying a spitter orb inside the window reflects it (parry tennis)")
	var tennis_kill: bool = false
	for i in 90:
		await physics_frame
		if not is_instance_valid(spit_t) or spit_t.dead:
			tennis_kill = true
			break
	check(tennis_kill, "the reflected orb one-shots its own spitter (30 heavy)")
	p.do_guard(false)

	# Through-wall attacks (Kazuo, 2026-11-30 23:10: a spitter
	# attacked him through the catacombs roof/walls): a spitter
	# whose lob arc is blocked by real cover must hold fire, an
	# orb in flight must splat on world geometry, and both must
	# work again once the wall is gone. The wall here is building
	# height (7 m) - a LOW wall can legitimately be lobbed over,
	# which is the bog spitter's designed behaviour.
	var spit_w = load("res://src/entities/enemies/grave_spitter.tscn").instantiate()
	gym.add_child(spit_w)
	spit_w.global_position = Vector3(6, 0.3, 2)
	spit_w.shoot_cooldown = 0.05
	p.global_position = Vector3(0, 0.3, 2)
	p.velocity = Vector3.ZERO
	p.hurt_left = 0.0
	p.invuln_left = 0.0
	var block_body := StaticBody3D.new()
	var block_col := CollisionShape3D.new()
	var block_box := BoxShape3D.new()
	block_box.size = Vector3(0.6, 7.0, 4.0)
	block_col.shape = block_box
	block_col.position = Vector3(0, 3.5, 0)
	block_body.add_child(block_col)
	gym.add_child(block_body)
	block_body.global_position = Vector3(3, 0, 2)
	var fired_through_wall: bool = false
	var hurt_through_wall: bool = false
	for i in 150:
		await physics_frame
		if not get_nodes_in_group("projectiles").is_empty():
			fired_through_wall = true
		if p.hurt_left > 0.0:
			hurt_through_wall = true
	check(not fired_through_wall, "spitter holds fire with no line of sight (wall between)")
	check(not hurt_through_wall, "player is never hurt through the wall")
	var orb_w = load("res://src/entities/enemies/spitter_projectile.tscn").instantiate()
	gym.add_child(orb_w)
	orb_w.launch(Vector3(6, 1.6, 2), Vector3(0, 1.1, 2), 0.55, 22.0)
	var orb_splatted: bool = false
	for i in 60:
		await physics_frame
		if not is_instance_valid(orb_w):
			orb_splatted = true
			break
		if orb_w.global_position.x < 2.6:
			break  # crossed the wall plane still alive
	check(orb_splatted and p.hurt_left <= 0.0, "orb splats on world geometry instead of passing through")
	block_body.queue_free()
	spit_w.shoot_cooldown = 0.05
	var fired_open: bool = false
	for i in 150:
		await physics_frame
		if not get_nodes_in_group("projectiles").is_empty():
			fired_open = true
			break
	check(fired_open, "spitter fires again once line of sight is open")
	spit_w.queue_free()
	for leftover in get_nodes_in_group("projectiles"):
		leftover.queue_free()
	await physics_frame

	# Domino: a launched skeleton bowls the one standing behind it.
	var skel_d1 = load("res://src/entities/enemies/crypt_skeleton.tscn").instantiate()
	gym.add_child(skel_d1)
	skel_d1.global_position = Vector3(0, 0.3, 5)
	skel_d1.player = null
	var skel_d2 = load("res://src/entities/enemies/crypt_skeleton.tscn").instantiate()
	gym.add_child(skel_d2)
	skel_d2.global_position = Vector3(1.0, 0.3, 5)
	skel_d2.player = null
	await physics_frame
	skel_d1.take_hit(14, skel_d1.global_position + Vector3(-1, 0, 0), {"heavy": true})
	var domino: bool = false
	for i in 25:
		await physics_frame
		if skel_d2.hp < skel_d2.hp_max:
			domino = true
			break
	check(domino and skel_d2.hp == skel_d2.hp_max - 10, "launched skeleton deals 10 domino damage to the skeleton in its path")
	check(skel_d2.stagger > 0.0 or skel_d2.windup == -1.0, "domino hit staggers its victim")
	skel_d1.queue_free()
	skel_d2.queue_free()

	# Brazier: one hit detonates — kills beside it, chains, shatters graves.
	p.global_position = Vector3(-8, 0.3, -6)
	p.velocity = Vector3.ZERO
	var brz_a = load("res://src/world/prefabs/oil_brazier.tscn").instantiate()
	gym.add_child(brz_a)
	brz_a.global_position = Vector3(14, 0, -6)
	var brz_b = load("res://src/world/prefabs/oil_brazier.tscn").instantiate()
	gym.add_child(brz_b)
	brz_b.global_position = Vector3(17, 0, -6)
	var skel_brz = load("res://src/entities/enemies/crypt_skeleton.tscn").instantiate()
	gym.add_child(skel_brz)
	skel_brz.global_position = Vector3(16, 0.3, -6)
	skel_brz.player = null
	var grave_brz = load("res://src/world/prefabs/gravestone.tscn").instantiate()
	gym.add_child(grave_brz)
	grave_brz.global_position = Vector3(11.5, 0, -6)
	await physics_frame
	await physics_frame
	var tier_brz: int = p.armor.tier
	brz_a.take_hit(10, p.global_position, {})
	await physics_frame
	await physics_frame
	check(not is_instance_valid(skel_brz) or skel_brz.dead, "brazier explosion deals 40 heavy to the skeleton beside it")
	check(not is_instance_valid(brz_b), "brazier chain-detonates the brazier 3 m away (it exploded)")
	check(not is_instance_valid(grave_brz), "brazier explosion shatters the grave in radius")
	check(p.armor.tier == tier_brz, "player outside the 2.2 m splash takes no brazier damage")

	# --- Belfry Crow: hover, telegraph, swoop; air/boomerang/parry kills ---
	var crow1 = load("res://src/entities/enemies/belfry_crow.tscn").instantiate()
	gym.add_child(crow1)
	crow1.global_position = Vector3(12, 2.7, -6)
	p.global_position = Vector3(-8, 0.3, 8)
	p.velocity = Vector3.ZERO
	for i in 15:
		await physics_frame
	var crow_y1: float = crow1.global_position.y
	for i in 30:
		await physics_frame
	check(absf(crow1.global_position.y - crow_y1) < 0.5 and crow1.global_position.y > 2.2, "crow hovers at anchor height (zero gravity, no fall)")
	p.global_position = Vector3(12, 0.3, -3)
	p.invuln_left = 30.0
	var crow_windup: bool = false
	for i in 150:
		await physics_frame
		if crow1.state == "windup":
			crow_windup = true
			break
	check(crow_windup, "crow enters telegraphed windup when the player is in aggro range")
	var crow_swoop: bool = false
	for i in 150:
		await physics_frame
		if crow1.state == "swoop":
			crow_swoop = true
			break
	check(crow_swoop, "crow swoops after the 0.55 s telegraph")
	p.invuln_left = 0.0

	# Air slash one-shots a crow met mid-jump.
	var crow2 = load("res://src/entities/enemies/belfry_crow.tscn").instantiate()
	gym.add_child(crow2)
	crow2.global_position = Vector3(1.2, 1.5, 2)
	crow2.cooldown = 999.0
	for i in 25:
		await physics_frame
		if p.is_on_floor() and p.fsm.current_name == "locomotion":
			break
	p.global_position = Vector3(0, 0.3, 2)
	p.velocity = Vector3.ZERO
	face(p, p.global_position + Vector3(5, 0, 0))
	crow2.global_position = Vector3(1.2, 1.5, 2)
	await physics_frame
	p.do_jump_press()
	for i in 8:
		await physics_frame
		if p.fsm.current_name == "aerial":
			break
	p.do_attack_press()
	var crow2_dead: bool = false
	for i in 15:
		await physics_frame
		if not is_instance_valid(crow2) or crow2.dead:
			crow2_dead = true
			break
	check(crow2_dead, "one air slash kills a crow (10 hp) and pays the kill")

	# Boomerang one-shots a crow across the gap.
	var crow3 = load("res://src/entities/enemies/belfry_crow.tscn").instantiate()
	gym.add_child(crow3)
	crow3.global_position = Vector3(5, 1.3, 2)
	crow3.cooldown = 999.0
	for i in 30:
		await physics_frame
		if p.is_on_floor() and p.fsm.current_name == "locomotion":
			break
	p.global_position = Vector3(0, 0.3, 2)
	p.velocity = Vector3.ZERO
	face(p, crow3.global_position)
	crow3.global_position = Vector3(5, 1.3, 2)
	p.repair_shield()
	await physics_frame
	check(p.try_throw_shield(), "shield throw launches at the crow")
	var crow3_dead: bool = false
	for i in 90:
		await physics_frame
		if not is_instance_valid(crow3) or crow3.dead:
			crow3_dead = true
			break
	check(crow3_dead, "one shield boomerang kills a crow")
	# Phase A physical shield: the crow3 disc is still flying
	# home, and a parry is impossible until it lands - in play
	# that race is the throw's real tradeoff; here the parry
	# segment starts once the arm is whole again.
	for i in 240:
		await physics_frame
		if not p.shield_in_flight:
			break

	# Parry swat: guard the swoop inside the window and the crow dies.
	var crow4 = load("res://src/entities/enemies/belfry_crow.tscn").instantiate()
	gym.add_child(crow4)
	crow4.global_position = Vector3(4, 1.6, 2)
	crow4.cooldown = 0.0
	for i in 25:
		await physics_frame
		if p.is_on_floor() and p.fsm.current_name == "locomotion":
			break
	p.global_position = Vector3(0, 0.3, 2)
	p.velocity = Vector3.ZERO
	p.hurt_left = 0.0
	p.invuln_left = 0.0
	p.shield_broken = false
	p.shield_durability = p.cfg.shield_max_durability
	var dur_before: float = p.shield_durability
	var guarding: bool = false
	var crow4_dead: bool = false
	for i in 240:
		await physics_frame
		if not is_instance_valid(crow4) or crow4.dead:
			crow4_dead = true
			break
		face(p, crow4.global_position)
		# Phase A: the crow3 disc may still be out - no guard
		# until it lands, so only latch the guard once the arm
		# is whole again.
		if not guarding and not p.shield_in_flight and crow4.state == "swoop" and crow4.global_position.distance_to(p.global_position + Vector3(0, 0.7, 0)) < 1.85:
			# 1.85: just outside the swoop's 1.7 m catch sphere
			# (widened 2026-12-01 with the crow reach fix) — the
			# latest moment a snapped-up guard can still parry.
			p.do_guard(true)
			guarding = true
		if guarding and p.fsm.current_name == "guard":
			p.guard_age = 0.05
	check(crow4_dead, "parrying the swoop swats the crow out of the air")
	check(p.shield_durability == dur_before, "parry swat costs 0 shield durability")
	p.do_guard(false)

	# --- Counter-play clang rules: Boneguard / Warden / Crow ---
	var bg2 = load("res://src/entities/enemies/shielded_boneguard.tscn").instantiate()
	gym.add_child(bg2)
	bg2.global_position = Vector3(60, 0.3, 60)
	var clang_seen: Array = [false]
	bg2.hit_blocked.connect(func(_pos: Vector3, _b: bool) -> void: clang_seen[0] = true)
	var bg_hp: int = bg2.hp
	bg2.take_hit(10, bg2.global_position + Vector3(0, 0, -2), {"melee": true})
	check(bg2.hp == bg_hp and clang_seen[0], "boneguard: frontal light hit CLANGS off the shield (0 damage)")
	bg2.take_hit(10, bg2.global_position + Vector3(0, 2, 0), {"heavy": true, "plunge": true})
	check(bg2.shield_broken_guard, "boneguard: downward plunge shatters the shield instantly")
	check(bg2.hp < bg_hp, "boneguard: plunge damage lands after the shatter")
	bg2.queue_free()
	var wd2 = load("res://src/entities/enemies/bell_tower_warden.tscn").instantiate()
	gym.add_child(wd2)
	wd2.global_position = Vector3(70, 0.3, 60)
	var wd_hp: int = wd2.hp
	wd2.take_hit(10, wd2.global_position + Vector3(0, 0, -2), {"melee": true})
	check(wd2.hp == wd_hp, "warden: frontal light swing CLANGS off the guarded neutral stance")
	wd2.take_hit(10, wd2.global_position + Vector3(0, 0, 2), {"melee": true})
	check(wd2.hp == wd_hp - 10, "warden: back-strike lands full damage")
	wd2.stagger = 1.0
	wd2.take_hit(10, wd2.global_position + Vector3(0, 0, -2), {"melee": true})
	check(wd2.hp == wd_hp - 30, "warden: recovery hits deal double, guard down")
	wd2.queue_free()
	var cw2 = load("res://src/entities/enemies/belfry_crow.tscn").instantiate()
	gym.add_child(cw2)
	cw2.global_position = Vector3(80, 2.6, 60)
	var cw_hp: int = cw2.hp
	cw2.take_hit(10, cw2.global_position + Vector3(0, -1, 0), {"melee": true})
	check(cw2.hp == cw_hp and not cw2.dead, "crow: low ground swing whistles under the hover")
	cw2.take_hit(10, cw2.global_position, {"air": true})
	check(cw2.dead, "crow: mid-air slash connects and kills")
	cw2.queue_free()

	# --- Heavy Overhead Chop (grounded Triangle/C) ---
	p.invuln_left = 5.0
	var bg3 = load("res://src/entities/enemies/shielded_boneguard.tscn").instantiate()
	gym.add_child(bg3)
	bg3.global_position = Vector3(3.5, 0.3, -2)
	bg3.cooldown = 999.0
	p.global_position = bg3.global_position + Vector3(0, 0.1, 1.9)
	p.velocity = Vector3.ZERO
	face(p, bg3.global_position)
	for i in 30:
		await physics_frame
		if p.is_on_floor() and p.fsm.current_name == "locomotion":
			break
	p.do_heavy_attack_press()
	var bg_broke: bool = false
	for i in 45:
		await physics_frame
		if bg3.shield_broken_guard:
			bg_broke = true
			break
	check(bg_broke, "heavy chop: one grounded chop shatters a frontal boneguard shield (22 heavy)")
	check(bg3.hp == bg3.hp_max, "heavy chop: the shattering hit is absorbed by the shield (no HP leak)")
	bg3.queue_free()
	var wd3 = load("res://src/entities/enemies/bell_tower_warden.tscn").instantiate()
	gym.add_child(wd3)
	wd3.global_position = Vector3(-3.5, 0.3, -2)
	wd3.cooldown = 999.0
	var wd_hp2: int = wd3.hp
	p.global_position = wd3.global_position + Vector3(0, 0.1, 1.9)
	p.velocity = Vector3.ZERO
	face(p, wd3.global_position)
	for i in 30:
		await physics_frame
		if p.is_on_floor() and p.fsm.current_name == "locomotion":
			break
	var chop_dmg: int = p.cfg.heavy_chop_damage
	if p.armor.tier == ArmorState.Tier.GOLD:
		chop_dmg += p.cfg.gold_finisher_bonus_damage
	p.do_heavy_attack_press()
	for i in 45:
		await physics_frame
		if wd3.hp < wd_hp2:
			break
	check(wd3.hp == wd_hp2 - chop_dmg, "heavy chop: pierces the warden's guarded neutral for full damage")
	wd3.queue_free()
	# Airborne plunge press still routes to Air Plunge.
	p.global_position = Vector3(0, 3.0, 2)
	p.velocity = Vector3.ZERO
	var saw_plunge: bool = false
	for i in 40:
		await physics_frame
		if p.fsm.current_name == "aerial":
			p.do_plunge_press()
		if p.fsm.current_name == "plunge":
			saw_plunge = true
			break
	check(saw_plunge, "airborne plunge press still triggers Air Plunge")
	for i in 40:
		await physics_frame
		if p.is_on_floor() and p.fsm.current_name == "locomotion":
			break

	# --- Phase B: dual hitstop, swept melee, heavy branch,
	# attack director, Warden Phase 2 ---
	var SkelSceneB = load("res://src/entities/enemies/crypt_skeleton.tscn")
	# Clear the stage: park leftover gym enemies far away, SPREAD
	# OUT — stacking them on one point makes their separation /
	# depenetration fling bodies across the gym at physics-solver
	# speeds, and a flung enemy can intercept the player mid-test.
	var park_i: int = 0
	for e in get_nodes_in_group("enemies"):
		e.global_position = Vector3(34 + park_i * 4, 0, 34)
		park_i += 1
	# Fight on solid FloorA interior: (0,0,0) is the FloorA/
	# PlatformB CSG seam — bodies sink through it within a
	# frame or two and mantle-grab passers-by (probe-verified).
	p.global_position = Vector3(-2, 0.3, 0)
	p.velocity = Vector3.ZERO
	p.invuln_left = 999.0
	p.combo_step = 0
	await physics_frame
	# Dual hitstop: a committed windup (past the 45% poise point,
	# so the light hit cannot cancel it) freezes mid-swing for
	# exactly the player's hitstop, then resumes.
	var hs = SkelSceneB.instantiate()
	root.add_child(hs)
	hs.global_position = Vector3(-2, 0.3, -1.3)
	hs.hp = 200
	hs.cooldown = 999.0
	hs.windup = 0.30  # >= 45% of the 0.42 s telegraph: committed
	await physics_frame
	face(p, hs.global_position)
	p.perform_swing_hit()
	check(hs.hitstop_left > 0.0, "dual hitstop: a landed hit freezes the struck enemy")
	var hs_windup: float = hs.windup
	for i in 2:
		await physics_frame
	check(hs.windup == hs_windup, "dual hitstop: windup does not advance while frozen")
	for i in 12:
		await physics_frame
	check(hs.windup > hs_windup or hs.windup < 0.0, "dual hitstop: windup resumes after the freeze")
	hs.queue_free()
	# Swept melee: the target starts OUTSIDE step-0 range and is
	# moved into the arc mid-window — the swept query must catch
	# it, and the per-swing hit set must hit it exactly once.
	var sw = SkelSceneB.instantiate()
	root.add_child(sw)
	sw.global_position = Vector3(1.2, 0.3, 0)
	sw.hp = 200
	sw.cooldown = 999.0
	sw.windup = -1.0
	p.global_position = Vector3(-2, 0.3, 0)
	p.velocity = Vector3.ZERO
	face(p, p.global_position + Vector3(5, 0, 0))
	# The hitstop segment can leave the knight airborne (the
	# struck skeleton lunges under him); settle before pressing.
	for i in 12:
		await physics_frame
		if p.is_on_floor() and p.fsm.current_name == "locomotion":
			break
	p.do_attack_press()
	for i in 4:
		await physics_frame
	check(p.fsm.current_name == "melee", "swept: combo swing started")
	sw.global_position = p.global_position + Vector3(1.5, 0, 0)
	for i in 30:
		await physics_frame
		if p.fsm.current_name == "locomotion":
			break
	check(sw.hp == 200 - p.cfg.combo_damage[0], "swept: target entering mid-window is hit exactly once")
	sw.queue_free()
	# Light -> Heavy branch: heavy pressed inside the cancel
	# window (t >= active_end) chains into the chop on combo end.
	var hb = SkelSceneB.instantiate()
	root.add_child(hb)
	hb.global_position = Vector3(-0.8, 0.3, 0)
	hb.hp = 200
	hb.cooldown = 999.0
	hb.windup = -1.0
	p.global_position = Vector3(-2, 0.3, 0)
	p.velocity = Vector3.ZERO
	face(p, hb.global_position)
	for i in 12:
		await physics_frame
		if p.is_on_floor() and p.fsm.current_name == "locomotion":
			break
	p.do_attack_press()
	for i in 14:  # t ~= 0.17: past step-0 active_end (0.14)
		await physics_frame
	check(p.fsm.current_name == "melee", "heavy branch: still in the combo step at the cancel window")
	p.do_heavy_attack_press()
	var saw_chop: bool = false
	for i in 40:
		await physics_frame
		if p.fsm.current_name == "heavy_chop":
			saw_chop = true
			break
	check(saw_chop, "heavy branch: combo chains into heavy_chop on combo end")
	for i in 40:
		await physics_frame
		if p.fsm.current_name == "locomotion":
			break
	# The knight still wears GOLD armor from the armor segment,
	# so the chop carries the gold finisher bonus like any other
	# heavy (same rule the direct-call chop checks use).
	var chop_expected: int = p.cfg.heavy_chop_damage
	if p.armor.tier == 3:  # ArmorState.Tier.GOLD
		chop_expected += p.cfg.gold_finisher_bonus_damage
	check(hb.hp == 200 - p.cfg.combo_damage[0] - chop_expected, "heavy branch: light hit then full chop damage")
	hb.queue_free()
	# Attack director: 3 skeletons in range, never more than 2
	# winding up at once, and the pack still attacks.
	var dir_pack: Array = []
	for k in 3:
		var pkb = SkelSceneB.instantiate()
		root.add_child(pkb)
		var ang: float = TAU * float(k) / 3.0
		pkb.global_position = p.global_position + Vector3(cos(ang) * 1.6, 0, sin(ang) * 1.6)
		pkb.cooldown = 0.0
		dir_pack.append(pkb)
	var peak_windups_b: int = 0
	var windup_starts_b: int = 0
	var was_winding: Array = [false, false, false]
	for i in 150:
		await physics_frame
		var now_winding: int = 0
		for k in 3:
			var w: bool = is_instance_valid(dir_pack[k]) and dir_pack[k].windup >= 0.0
			if w:
				now_winding += 1
				if not was_winding[k]:
					windup_starts_b += 1
			was_winding[k] = w
		peak_windups_b = maxi(peak_windups_b, now_winding)
	check(peak_windups_b >= 1 and peak_windups_b <= p.cfg.max_simultaneous_attackers, "director: simultaneous windups never exceed the token cap")
	check(windup_starts_b >= 2, "director: the pack still attacks in turns")
	for pkb in dir_pack:
		if is_instance_valid(pkb):
			pkb.queue_free()
	# Warden Phase 2: enrage below 50% (cooldown tightens), the
	# Sweep chains into a Whirlwind, and the Slam rings twice.
	var wd4 = load("res://src/entities/enemies/bell_tower_warden.tscn").instantiate()
	root.add_child(wd4)
	wd4.global_position = Vector3(-14, 0.3, 10)
	wd4.cooldown = 999.0
	await physics_frame
	var cd_before: float = wd4.attack_cooldown
	wd4.hp = int(wd4.hp_max * 0.6)
	wd4.take_hit(20, wd4.global_position + Vector3(0, 0, 2), {"heavy": true})
	check(wd4.phase2, "warden P2: dropping below 50% HP enrages")
	check(absf(wd4.attack_cooldown - cd_before * p.cfg.warden_phase2_cooldown_mult) <= 0.01, "warden P2: attack cooldown x0.75")
	check(wd4.show_boss_bar == false, "warden P2: still no boss bar in Stage 1")
	wd4.attack_variant = 0
	wd4.on_strike(2.0)
	check(wd4.attack_variant == 2 and wd4.windup >= 0.0, "warden P2: Sweep chains into a Whirlwind windup")
	wd4.windup = -1.0
	wd4.attack_variant = 1
	var rings_before: int = 0
	for ch in wd4.get_parent().get_children():
		if ch is Node3D and ch.get("source_pos") != null and ch != wd4:
			rings_before += 1
	wd4.on_strike(2.0)
	for i in 45:  # 0.75 s: past the 0.45 s echo delay
		await physics_frame
	var rings_after: int = 0
	for ch in wd4.get_parent().get_children():
		if ch is Node3D and ch.get("source_pos") != null and ch != wd4:
			rings_after += 1
	check(rings_after >= rings_before + 2, "warden P2: Slam emits a second shockwave ring")
	wd4.queue_free()
	p.invuln_left = 0.0

	# --- Maximo attack cycle: strike phase, whiffs, recovery ---
	# The strike ALWAYS fires (struck even on a whiff), the cone
	# re-tests every frame of a decaying lunge, damage lands at
	# most once per strike, the attacker then backs off — and
	# its director token frees only when recovery ends.
	CombatDirector.reset_shared()
	# Park every leftover enemy out of the arena (suite hygiene,
	# same pattern as the hitstop preamble): FloorA is the ring.
	var park_i2: int = 0
	for e in get_nodes_in_group("enemies"):
		if is_instance_valid(e) and not e.dead:
			e.global_position = Vector3(34 + park_i2 * 4, 0, 34)
			e.cooldown = 999.0
			e.windup = -1.0
			park_i2 += 1
	var CycScene = load("res://src/entities/enemies/crypt_skeleton.tscn")
	p.armor.tier = ArmorState.Tier.GOLD
	p.restore_armor()
	p.hurt_left = 0.0
	var cyc_hits: Array = [0]
	var cyc_conn := func(_tier: int, _hp: int) -> void: cyc_hits[0] += 1
	p.armor_changed.connect(cyc_conn)
	# (1) Whiff: the strike fires, the player steps out, no damage.
	var wk = CycScene.instantiate()
	gym.add_child(wk)
	wk.global_position = Vector3(-8, 0.3, -3)
	wk.cooldown = 999.0
	wk.rotation.y = 0.0  # faces -Z; the knight stands in front
	p.global_position = wk.global_position + Vector3(0, 0, -1.4)
	p.velocity = Vector3.ZERO
	p.invuln_left = 0.0
	p.hurt_invuln_left = 0.0
	for i in 10:
		await physics_frame
	var wk_struck: Array = [0]
	wk.struck.connect(func(_r: float, _s: bool) -> void: wk_struck[0] += 1)
	var hits_before: int = cyc_hits[0]
	wk.attack_variant = 0
	wk.cur_telegraph = 0.05
	wk.windup = 0.0
	var stepped: bool = false
	var wk_recovered: bool = false
	for i in 70:
		await physics_frame
		if wk_struck[0] > 0 and not stepped:
			stepped = true
			p.global_position = wk.global_position + Vector3(0, 0, 3.0)
			p.velocity = Vector3.ZERO
		if is_instance_valid(wk) and wk.recover_left >= 0.0:
			wk_recovered = true
	check(wk_struck[0] == 1, "cycle: the strike always fires at windup end (struck emitted)")
	check(cyc_hits[0] == hits_before, "cycle: strike whiffs when the player steps out (no damage)")
	check(wk_recovered, "cycle: a whiffed strike still flows into recovery")
	wk.queue_free()
	# (2) Lunge connect: 2.2 m out — beyond the static cone
	# reach (attack_range + 0.2 = 1.9) but inside the carry of
	# the decaying 5.0 lunge (~0.45 m over the phase).
	var lk = CycScene.instantiate()
	gym.add_child(lk)
	lk.global_position = Vector3(-4, 0.3, -3)
	lk.cooldown = 999.0
	lk.rotation.y = 0.0
	p.global_position = lk.global_position + Vector3(0, 0, -1.4)
	p.velocity = Vector3.ZERO
	p.invuln_left = 0.0
	p.hurt_invuln_left = 0.0
	for i in 10:
		await physics_frame
	hits_before = cyc_hits[0]
	# Step out to lunge-test distance the same frame the
	# windup starts, so the chase brain never gets a say.
	p.global_position = lk.global_position + Vector3(0, 0, -2.2)
	p.velocity = Vector3.ZERO
	lk.attack_variant = 0
	lk.cur_telegraph = 0.05
	lk.windup = 0.0
	for i in 50:
		await physics_frame
	check(cyc_hits[0] == hits_before + 1, "cycle: lunging strike connects beyond static range (the lunge carries the hit)")
	lk.queue_free()
	for i in 60:
		await physics_frame
		if p.is_on_floor() and p.fsm.current_name == "locomotion":
			break
	# (3) Exactly once: the knight is pinned inside the cone
	# for the whole phase with i-frames stripped — only the
	# strike's own once-per-strike guard can save him.
	var ok1 = CycScene.instantiate()
	gym.add_child(ok1)
	ok1.global_position = Vector3(-8, 0.3, 3)
	ok1.cooldown = 999.0
	ok1.rotation.y = 0.0
	var pin: Vector3 = ok1.global_position + Vector3(0, 0, -1.2)
	p.global_position = pin
	p.velocity = Vector3.ZERO
	p.invuln_left = 0.0
	p.hurt_invuln_left = 0.0
	for i in 10:
		await physics_frame
	hits_before = cyc_hits[0]
	ok1.attack_variant = 0
	ok1.cur_telegraph = 0.05
	ok1.windup = 0.0
	for i in 45:
		await physics_frame
		p.global_position = pin
		p.velocity = Vector3.ZERO
		p.invuln_left = 0.0
		p.hurt_invuln_left = 0.0
		p.hurt_left = 0.0
	check(cyc_hits[0] == hits_before + 1, "cycle: a stationary player is hit exactly once per strike")
	ok1.queue_free()
	for i in 60:
		await physics_frame
		if p.is_on_floor() and p.fsm.current_name == "locomotion":
			break
	# (4) Recovery: he backs off, cannot re-wind up until the
	# window ends, then the cycle loops and he attacks again.
	var rk = CycScene.instantiate()
	gym.add_child(rk)
	rk.global_position = Vector3(-4, 0.3, 3)
	rk.cooldown = 999.0
	rk.rotation.y = 0.0
	p.global_position = rk.global_position + Vector3(0, 0, -1.2)
	p.velocity = Vector3.ZERO
	p.invuln_left = 999.0  # isolate movement: no hurt knockback
	for i in 10:
		await physics_frame
	rk.attack_variant = 0
	rk.cur_telegraph = 0.05
	rk.cooldown = 0.0
	rk.windup = 0.0
	var rec_start_dist: float = -1.0
	var rec_later_dist: float = -1.0
	var rec_frame: int = -1
	var rec_end_frame: int = -1
	var second_windup_frame: int = -1
	var wound_during: bool = false
	var saw_recovery: bool = false
	for i in 280:
		await physics_frame
		if not is_instance_valid(rk):
			break
		var rec_now: bool = rk.recover_left >= 0.0
		if rec_now:
			saw_recovery = true
			if rec_frame < 0:
				rec_frame = i
				rec_start_dist = rk.global_position.distance_to(p.global_position)
			elif rec_later_dist < 0.0 and i >= rec_frame + 20:
				rec_later_dist = rk.global_position.distance_to(p.global_position)
		if saw_recovery and not rec_now and rec_end_frame < 0:
			rec_end_frame = i
		if rec_end_frame >= 0 and rk.windup >= 0.0 and second_windup_frame < 0:
			second_windup_frame = i
		if rk.windup >= 0.0 and (rk._strike_live or rec_now):
			wound_during = true
	check(saw_recovery, "cycle: recovery follows the strike phase")
	check(rec_later_dist > rec_start_dist + 0.25, "cycle: the attacker backs off during recovery")
	check(not wound_during, "cycle: no re-windup during strike or recovery")
	check(rec_end_frame > 0 and second_windup_frame > rec_end_frame, "cycle: re-windup only after recovery ends (the loop re-approaches)")
	rk.queue_free()
	# (5) Token handoff: with the cap full, a third attacker
	# cannot wind up until the first finishes RECOVERY — not
	# merely its strike.
	CombatDirector.reset_shared()
	p.invuln_left = 999.0
	var tk: Array = []
	for k in 3:
		var t = CycScene.instantiate()
		gym.add_child(t)
		var ang: float = TAU * float(k) / 3.0
		t.global_position = p.global_position + Vector3(cos(ang) * 1.6, 0, sin(ang) * 1.6)
		t.cooldown = 0.0
		tk.append(t)
	var pair_ready: bool = false
	for i in 90:
		await physics_frame
		var winding: int = 0
		for t in tk:
			if is_instance_valid(t) and t.windup >= 0.0:
				winding += 1
		if winding == 2:
			pair_ready = true
			break
	check(pair_ready, "cycle tokens: two attackers wind up, the third waits (setup)")
	var ta = null
	var tb = null
	var tc = null
	for t in tk:
		if t.windup >= 0.0 and ta == null:
			ta = t
		elif t.windup >= 0.0:
			tb = t
		else:
			tc = t
	if ta != null and tb != null and tc != null:
		tb.windup = -1.0  # B holds its token but sits the drill out
		tb.cooldown = 999.0
		ta.cur_telegraph = 0.05  # A's strike fires almost at once
		var a_rec_end: int = -1
		var a_saw_rec: bool = false
		var c_windup_frame: int = -1
		var c_early: bool = false
		for i in 240:
			await physics_frame
			if not is_instance_valid(ta) or not is_instance_valid(tc):
				break
			if ta.recover_left >= 0.0:
				a_saw_rec = true
			if a_saw_rec and ta.recover_left < 0.0 and a_rec_end < 0:
				a_rec_end = i
				ta.cooldown = 999.0  # A sits out too: C is next by right
			if tc.windup >= 0.0:
				if c_windup_frame < 0:
					c_windup_frame = i
				# The token changes hands inside A's recovery-end
				# processing, so C's windup may share that frame -
				# but it must never overlap A's live strike/recovery.
				if ta._strike_live or ta.recover_left >= 0.0:
					c_early = true
			if a_rec_end >= 0 and c_windup_frame >= 0:
				break
		check(a_rec_end > 0, "cycle tokens: first attacker passes through recovery")
		check(c_windup_frame >= 0 and not c_early, "cycle tokens: the third attacker winds up only after the first finishes recovery")
	for t in tk:
		if is_instance_valid(t):
			t.queue_free()
	CombatDirector.reset_shared()
	# (6) Windup ground sector: visible while winding up, sized
	# to the variant's true reach, gone the frame the strike begins.
	var sc = CycScene.instantiate()
	gym.add_child(sc)
	sc.global_position = Vector3(-6, 0.3, 0)
	sc.cooldown = 999.0
	sc.rotation.y = 0.0
	p.global_position = sc.global_position + Vector3(0, 0, -1.3)
	p.velocity = Vector3.ZERO
	p.invuln_left = 999.0
	for i in 10:
		await physics_frame
	sc.attack_variant = 0
	sc.windup = 0.0
	await physics_frame
	await physics_frame
	check(sc._sector != null and sc._sector.visible, "sector: ground sector shows during windup")
	var expect_r: float = sc.attack_range + 0.2 + p.cfg.enemy_strike_lunge_speed * p.cfg.enemy_strike_duration
	check(absf(sc.strike_sector_radius(0) - expect_r) < 0.001, "sector: radius = hit radius + lunge travel for the variant")
	check(absf(sc._sector.mesh.get_aabb().size.z - expect_r) < 0.05, "sector: the drawn fan reaches the promised radius")
	check(sc.strike_sector_radius(1) > expect_r, "sector: the leap-chop sector reaches farther (lunge 7.0 x 0.26 s)")
	sc.cur_telegraph = 0.05
	var sector_hidden: bool = false
	for i in 30:
		await physics_frame
		if not sc._sector.visible:
			sector_hidden = true
			break
	check(sector_hidden, "sector: hides the frame the strike begins")
	sc.queue_free()
	p.armor_changed.disconnect(cyc_conn)
	p.invuln_left = 0.0

	# --- Phase C: return-leg hits, mid-air throw, disc ignition ---
	# (Runs BEFORE any relic grant: ignition here must come from
	# a brazier, never from the Flameblade.)
	p.invuln_left = 999.0
	p.rig.lock_target = null
	p.repair_shield()
	var SkelSceneC = load("res://src/entities/enemies/crypt_skeleton.tscn")
	# Return leg: the outbound target sits on the throw line; a
	# stationary spitter sits on the RETURN line only (the
	# knight steps north after the disc passes, bending the
	# homeward path onto it). The hit set clears at the
	# turnaround, so the spitter is a fresh target coming home.
	var ret_a = SkelSceneC.instantiate()
	root.add_child(ret_a)
	ret_a.global_position = Vector3(-3, 0.3, -4)
	ret_a.hp = 100
	ret_a.move_speed = 0.0
	ret_a.cooldown = 999.0
	var ret_b = load("res://src/entities/enemies/grave_spitter.tscn").instantiate()
	root.add_child(ret_b)
	ret_b.global_position = Vector3(-0.7, 0.3, -2.5)
	p.global_position = Vector3(-6, 0.3, -4)
	p.velocity = Vector3.ZERO
	await physics_frame
	face(p, ret_a.global_position)
	p.repair_shield()
	check(p.try_throw_shield(), "phase C: throw launches on the return-leg row")
	for i in 90:
		await physics_frame
		if ret_a.hp < 100:
			break
	check(ret_a.hp == 100 - p.cfg.throw_damage, "return leg: outbound target hit once on the way out")
	p.global_position = Vector3(-6, 0.3, -1)
	p.velocity = Vector3.ZERO
	var ret_hit: bool = false
	for i in 150:
		await physics_frame
		if ret_b.hp < ret_b.hp_max:
			ret_hit = true
			break
	check(ret_hit and ret_b.hp == ret_b.hp_max - p.cfg.throw_damage, "return leg: disc hits a fresh target on the way home")
	for i in 300:
		await physics_frame
		if not p.shield_in_flight:
			break
	ret_a.queue_free()
	ret_b.queue_free()
	# Mid-air throw: launched while falling, the throw grants
	# hang-time (velocity.y floored at the tuning value).
	p.global_position = Vector3(-2, 3.0, -4)
	p.velocity = Vector3(0, -5.0, 0)
	await physics_frame
	p.velocity = Vector3(0, -5.0, 0)
	face(p, p.global_position + Vector3(5, 0, 0))
	p.repair_shield()
	check(p.try_throw_shield(), "mid-air throw: launches while airborne")
	check(absf(p.velocity.y - p.cfg.throw_air_hang_velocity) < 0.001, "mid-air throw: hang-time floors velocity.y at the tuning value")
	for i in 300:
		await physics_frame
		if not p.shield_in_flight:
			break
	check(not p.shield_in_flight, "mid-air throw: disc comes home")
	p.global_position = Vector3(-6, 0.3, -4)
	p.velocity = Vector3.ZERO
	await physics_frame
	# Disc ignition: a lit brazier on the flight line sets the
	# disc ablaze — it lights the unlit brazier beyond it,
	# deals +50% to the skeleton, and detonates the oil
	# brazier past the skeleton (all proximity, ground plane).
	var brz_lit = load("res://src/world/prefabs/brazier_fire.tscn").instantiate()
	root.add_child(brz_lit)
	brz_lit.global_position = Vector3(-4, 0.3, -4)
	var brz_unlit = load("res://src/world/prefabs/brazier_fire.tscn").instantiate()
	brz_unlit.lit = false
	root.add_child(brz_unlit)
	brz_unlit.global_position = Vector3(-2, 0.3, -4)
	var ign_skel = SkelSceneC.instantiate()
	root.add_child(ign_skel)
	ign_skel.global_position = Vector3(0, 0.3, -4)
	ign_skel.hp = 100
	ign_skel.move_speed = 0.0
	ign_skel.cooldown = 999.0
	var oil_c = load("res://src/world/prefabs/oil_brazier.tscn").instantiate()
	root.add_child(oil_c)
	oil_c.global_position = Vector3(5, 0.3, -3.3)
	p.global_position = Vector3(-6, 0.3, -4)
	p.velocity = Vector3.ZERO
	await physics_frame
	face(p, ign_skel.global_position)
	p.repair_shield()
	check(p.try_throw_shield(), "ignition: throw launches along the brazier row")
	for i in 150:
		await physics_frame
		if ign_skel.hp < 100:
			break
	check(ign_skel.hp == 100 - int(round(p.cfg.throw_damage * p.cfg.disc_ignite_damage_mult)), "ignition: brazier-lit disc deals +50%")
	check(brz_unlit.lit, "ignition: the burning disc lights the unlit brazier it passes")
	var oil_gone: bool = false
	for i in 150:
		await physics_frame
		if not is_instance_valid(oil_c) or oil_c.exploded:
			oil_gone = true
			break
	check(oil_gone, "ignition: the burning disc detonates the oil brazier it passes")
	for i in 300:
		await physics_frame
		if not p.shield_in_flight:
			break
	brz_lit.queue_free()
	brz_unlit.queue_free()
	ign_skel.queue_free()
	if is_instance_valid(oil_c):
		oil_c.queue_free()
	# Ignition rings plunge bells: a plain disc is refused by
	# the plunge bell (wrong tool), but once a lit brazier on
	# the flight line sets it ablaze, the same pass rings it.
	# The knight stays on the proven z=-4 floor and throws a
	# diagonal; the bell and brazier float on that line (the
	# z=-8 row has no floor — standing there drops the knight
	# out of the world, as a probe run proved by his death).
	var bell_c = load("res://src/world/prefabs/bell_switch.tscn").instantiate()
	root.add_child(bell_c)
	bell_c.global_position = Vector3(0, 0.3, -8)
	bell_c.requires_plunge = true
	p.global_position = Vector3(-6, 0.3, -4)
	p.velocity = Vector3.ZERO
	await physics_frame
	face(p, bell_c.global_position)
	p.repair_shield()
	check(p.try_throw_shield(), "bell: plain throw launches")
	for i in 300:
		await physics_frame
		if not p.shield_in_flight:
			break
	check(not bell_c.has_rung, "bell: plain disc cannot ring a plunge bell")
	var brz_bell = load("res://src/world/prefabs/brazier_fire.tscn").instantiate()
	root.add_child(brz_bell)
	brz_bell.global_position = Vector3(-3, 0.3, -6)
	p.repair_shield()
	face(p, bell_c.global_position)
	check(p.try_throw_shield(), "bell: second throw launches")
	for i in 150:
		await physics_frame
		if bell_c.has_rung:
			break
	check(bell_c.has_rung, "bell: ignited disc rings the plunge bell across the row")
	for i in 300:
		await physics_frame
		if not p.shield_in_flight:
			break
	bell_c.queue_free()
	brz_bell.queue_free()

	# --- Relics, bone debris, the honest arc & lives (Arcade) ----
	p.invuln_left = 999.0
	p.global_position = Vector3(0, 0.3, 0)
	p.velocity = Vector3.ZERO
	var SkelScene = load("res://src/entities/enemies/crypt_skeleton.tscn")
	# Finisher tuning (audit fix): a PLAIN Heavy Chop (25) and a
	# PLAIN Air Plunge (24) each 1-shot the 24 HP skeleton. This
	# runs BEFORE any relic grant; armor is still Silver.
	var fin1 = SkelScene.instantiate()
	root.add_child(fin1)
	fin1.global_position = Vector3(0, 0.3, -1.6)
	await physics_frame
	face(p, fin1.global_position)
	p.perform_heavy_chop()
	check(not is_instance_valid(fin1) or fin1.dead, "finishers: plain heavy chop 1-shots a skeleton (25 >= 24)")
	var fin2 = SkelScene.instantiate()
	root.add_child(fin2)
	fin2.global_position = Vector3(3, 0.3, 0)
	await physics_frame
	p.global_position = fin2.global_position + Vector3(0, 0.1, 0)
	p.plunge_strike()
	check(not is_instance_valid(fin2) or fin2.dead, "finishers: plain plunge 1-shots a skeleton (24 >= 24)")
	p.pogo_chain = 0  # the bounce escalated the chain; restore it
	p.global_position = Vector3(0, 0.3, 0)
	p.velocity = Vector3.ZERO
	# Buffer expiry (audit fix): a dodge pressed mid-air dies of
	# old age after 0.18 s instead of firing haunted on landing.
	p.global_position = Vector3(0, 8.0, 6)
	p.velocity = Vector3.ZERO
	await physics_frame
	p.do_dodge_press()
	check(p.dodge_buffered, "buffers: fresh dodge press is buffered")
	for i in 16:
		await physics_frame
	check(not p.dodge_buffered, "buffers: dodge press expires after 0.18s (no haunted landing dodge)")
	p.global_position = Vector3(0, 0.3, 0)
	p.velocity = Vector3.ZERO
	await physics_frame
	# Separation (crowding fix): three skeletons spawned stacked
	# hunt as a spread pack, never a single column of bones.
	var pack: Array = []
	for off in [Vector3(0, 0, 3.5), Vector3(0.4, 0, 3.8), Vector3(-0.4, 0, 3.8)]:
		var m = SkelScene.instantiate()
		root.add_child(m)
		m.global_position = Vector3(0, 0.3, 8) + off
		pack.append(m)
	p.global_position = Vector3(0, 0.3, 8)
	p.velocity = Vector3.ZERO
	for i in 100:
		await physics_frame
	var min_pair: float = 99.0
	for a in 3:
		for b in range(a + 1, 3):
			var dd: float = pack[a].global_position.distance_to(pack[b].global_position)
			min_pair = minf(min_pair, dd)
	check(min_pair > 0.55, "separation: hunting pack spreads (min pairwise > 0.55m)")
	for m in pack:
		m.queue_free()
	p.global_position = Vector3(0, 0.3, 0)
	p.velocity = Vector3.ZERO
	await physics_frame
	# Attack direction: pushing forward must swing FORWARD even
	# with the model facing away and a bystander at the flank —
	# input wins, and the tightened snap cone cannot hijack.
	var dir_front = SkelScene.instantiate()
	root.add_child(dir_front)
	dir_front.global_position = Vector3(-6, 0.3, -6.0)
	dir_front.move_speed = 0.0
	dir_front.cooldown = 999.0
	var dir_flank = SkelScene.instantiate()
	root.add_child(dir_flank)
	dir_flank.global_position = Vector3(-3.4, 0.3, -3.2)
	dir_flank.move_speed = 0.0
	dir_flank.cooldown = 999.0
	p.global_position = Vector3(-6, 0.3, -4.0)
	p.velocity = Vector3.ZERO
	p.rig.yaw = 0.0
	p.body_pivot.rotation.y = 2.2
	p.set_move(Vector2(0, -1))
	await physics_frame
	p.do_attack_press()
	for i in 24:
		await physics_frame
	check(dir_front.hp < dir_front.hp_max, "attack direction: forward swing hits the enemy in front")
	check(dir_flank.hp == dir_flank.hp_max, "attack direction: flank bystander NOT snapped to (no sideways hijack)")
	check(PlayerCombat.facing_dir(p).dot(Vector3(0, 0, -1)) > 0.9, "attack direction: knight faces the pushed direction after the swing")
	p.set_move(Vector2.ZERO)
	dir_front.queue_free()
	dir_flank.queue_free()
	p.global_position = Vector3(0, 0.3, 0)
	p.velocity = Vector3.ZERO
	await physics_frame
	# Attack direction, standing case (mouse play): NO direction
	# held, camera facing +Z (rig.yaw = PI) while the model faces
	# -Z - a click-attack must face the CAMERA and hit the enemy
	# standing where the camera looks.
	var dir_cam = SkelScene.instantiate()
	root.add_child(dir_cam)
	dir_cam.global_position = Vector3(-6, 0.3, -2.0)
	dir_cam.move_speed = 0.0
	dir_cam.cooldown = 999.0
	p.global_position = Vector3(-6, 0.3, -4.0)
	p.velocity = Vector3.ZERO
	p.rig.yaw = PI
	p.body_pivot.rotation.y = 0.0
	p.set_move(Vector2.ZERO)
	await physics_frame
	p.do_attack_press()
	for i in 24:
		await physics_frame
	check(dir_cam.hp < dir_cam.hp_max, "attack direction: standing click-attack hits the enemy the camera faces")
	check(PlayerCombat.facing_dir(p).dot(Vector3(0, 0, 1)) > 0.9, "attack direction: standing attack faces camera-forward")
	dir_cam.queue_free()
	p.rig.yaw = 0.0
	p.global_position = Vector3(0, 0.3, 0)
	p.velocity = Vector3.ZERO
	await physics_frame

	# Flameblade: a light swing burns for exactly x1.5 (10 -> 15).
	var fs1 = SkelScene.instantiate()
	root.add_child(fs1)
	fs1.global_position = Vector3(0, 0.3, -1.6)
	await physics_frame
	p.grant_relic("flameblade")
	check(p.relics.has("flameblade"), "grant_relic: flameblade owned")
	p.combo_step = 0
	face(p, fs1.global_position)
	p.perform_swing_hit()
	check(fs1.hp == 24 - 15, "flameblade: light swing deals 15 (10 x 1.5)")
	fs1.queue_free()
	# Flameblade heavy chop: 22 x 1.5 = 33 one-shots a skeleton.
	var fs2 = SkelScene.instantiate()
	root.add_child(fs2)
	fs2.global_position = Vector3(0, 0.3, -1.6)
	await physics_frame
	face(p, fs2.global_position)
	p.perform_heavy_chop()
	check(not is_instance_valid(fs2) or fs2.dead, "flameblade: heavy chop deals 33 and kills outright")
	# Storm boomerang: the throw chains 10 to a nearby bystander.
	# Uses the gym's proven throw row (z = -4): the gym centre is
	# crowded enough to shove a teleported player mid-flight.
	p.grant_relic("storm_boomerang")
	var st1 = SkelScene.instantiate()
	root.add_child(st1)
	var st2 = SkelScene.instantiate()
	root.add_child(st2)
	p.global_position = Vector3(-6, 0.3, -4)
	p.velocity = Vector3.ZERO
	st1.global_position = Vector3(-6, 0.3, -6.2)
	st1.velocity = Vector3.ZERO
	st2.global_position = Vector3(-1.5, 0.3, -6.2)
	st2.velocity = Vector3.ZERO
	await physics_frame
	p.velocity = Vector3.ZERO
	face(p, st1.global_position)
	p.rig.lock_target = null  # an old lock-on would steal the throw's aim
	p.repair_shield()  # an earlier segment left the shield broken
	p.try_throw_shield()
	for i in 90:
		await physics_frame
		if st1.hp < st1.hp_max:
			break
	check(st1.hp < st1.hp_max, "storm: primary target struck by the throw")
	# Phase C: flameblade was granted BEFORE storm in this
	# segment, so Cinder Disc is live — the chain hit carries
	# the fire bonus on top of the storm damage.
	check(st2.hp == st2.hp_max - p.cfg.relic_storm_damage - p.cfg.cinder_disc_chain_fire_damage, "storm: chain lightning arcs 10 to the bystander (+6 cinder fire)")
	st1.queue_free()
	st2.queue_free()
	# Quake plunge: any-tier shockwave around the plunge strike.
	p.armor.tier = 2  # SILVER: the Gold ring must NOT be what fires
	p.grant_relic("quake_plunge")
	var qk_a = SkelScene.instantiate()
	root.add_child(qk_a)
	qk_a.global_position = Vector3(6, 0.3, 6)
	qk_a.hp = 100
	var qk_b = SkelScene.instantiate()
	root.add_child(qk_b)
	qk_b.global_position = Vector3(6, 0.3, 7.8)
	await physics_frame
	p.global_position = qk_a.global_position + Vector3(0, 0.1, 0)
	p.plunge_strike()
	# Phase A: plunge_strike now applies the Flameblade multiplier
	# (owned since the relic segment above), so the struck enemy
	# takes plunge x1.5 - and still no quake double-dip on top.
	check(qk_a.hp == 100 - int(round(p.cfg.plunge_damage * p.cfg.relic_flameblade_mult)), "quake: struck enemy takes only the plunge hit (no double-dip)")
	check(qk_b.hp == qk_b.hp_max - 14, "quake: shockwave deals 14 in Silver armor")
	qk_a.queue_free()
	qk_b.queue_free()
	# --- Phase A: flameblade multiplies spin + air slash too ---
	var fs3 = SkelScene.instantiate()
	root.add_child(fs3)
	fs3.global_position = p.global_position + Vector3(1.5, 0, 0)
	fs3.hp = 100
	await physics_frame
	p.perform_spin_slash()
	check(fs3.hp == 100 - int(round(p.cfg.spin_slash_damage * p.cfg.relic_flameblade_mult)), "flameblade: spin slash deals x1.5")
	fs3.hp = 100
	face(p, fs3.global_position)
	p.perform_air_slash()
	check(fs3.hp == 100 - int(round(p.cfg.air_slash_damage * p.cfg.relic_flameblade_mult)), "flameblade: air slash deals x1.5")
	fs3.queue_free()
	# --- Phase A: the thrown shield is physically gone ---
	p.rig.lock_target = null
	p.repair_shield()
	face(p, p.global_position + Vector3(5, 0, 0))
	check(p.try_throw_shield(), "throw launches while durability allows")
	check(p.shield_in_flight, "shield_in_flight set on throw")
	check(not p.get_node("BodyPivot/Visual/ShieldMesh").visible, "ShieldMesh hidden while the disc is out")
	p.do_guard(true)
	check(not p.guard_held, "guard input refused while shield is in flight")
	p.fsm.transition("guard", p)
	p.guard_age = 1.0  # outside the parry window: plain block path
	p.invuln_left = 0.0
	p.hurt_left = 0.0
	var tier_flight: int = p.armor.tier
	var res_flight: String = p.take_damage(1, p.global_position + Vector3(5, 0, 0))
	check(res_flight == "hurt" and p.armor.tier == tier_flight - 1, "no blocking while the shield is away (hit lands)")
	p.fsm.transition("locomotion", p)
	var returned: bool = false
	for i in 300:
		await physics_frame
		if not p.shield_in_flight:
			returned = true
			break
	check(returned and p.get_node("BodyPivot/Visual/ShieldMesh").visible, "shield returns: state + mesh restored")
	# --- Phase C: pre-ignited throws, cinder chain, tempest ---
	# (flameblade + storm + quake all owned since the relic
	# segment above: every synergy is live here.)
	p.invuln_left = 999.0
	p.rig.lock_target = null
	p.repair_shield()
	# Pre-ignition: no brazier anywhere near this row, yet the
	# throw burns from the hand (flameblade) and hits for +50%;
	# the chain bystander off the line takes storm + fire.
	var pre_skel = SkelScene.instantiate()
	root.add_child(pre_skel)
	pre_skel.global_position = Vector3(-2, 0.3, -4)
	pre_skel.hp = 100
	pre_skel.move_speed = 0.0
	pre_skel.cooldown = 999.0
	var chain_b = SkelScene.instantiate()
	root.add_child(chain_b)
	chain_b.global_position = Vector3(0.5, 0.3, -1.5)
	chain_b.hp = 100
	chain_b.move_speed = 0.0
	chain_b.cooldown = 999.0
	p.global_position = Vector3(-6, 0.3, -4)
	p.velocity = Vector3.ZERO
	await physics_frame
	face(p, pre_skel.global_position)
	p.repair_shield()
	check(p.try_throw_shield(), "cinder disc: throw launches")
	for i in 120:
		await physics_frame
		if pre_skel.hp < 100:
			break
	check(pre_skel.hp == 100 - int(round(p.cfg.throw_damage * p.cfg.disc_ignite_damage_mult)), "cinder disc: flameblade pre-ignites the throw (+50%, no brazier)")
	check(chain_b.hp == 100 - p.cfg.relic_storm_damage - p.cfg.cinder_disc_chain_fire_damage, "cinder disc: storm chain hits carry fire damage")
	for i in 300:
		await physics_frame
		if not p.shield_in_flight:
			break
	pre_skel.queue_free()
	chain_b.queue_free()
	# Tempest Counter: a perfect parry answers with chain
	# lightning — the attacker is only staggered, its two
	# nearest allies take the storm (plus cinder fire).
	var tmp_a = SkelScene.instantiate()
	root.add_child(tmp_a)
	tmp_a.global_position = Vector3(-4, 0.3, -4)
	tmp_a.hp = 100
	tmp_a.move_speed = 0.0
	tmp_a.cooldown = 999.0
	var tmp_b1 = SkelScene.instantiate()
	root.add_child(tmp_b1)
	tmp_b1.global_position = Vector3(-3.4, 0.3, -2.4)
	tmp_b1.hp = 100
	tmp_b1.move_speed = 0.0
	tmp_b1.cooldown = 999.0
	var tmp_b2 = SkelScene.instantiate()
	root.add_child(tmp_b2)
	tmp_b2.global_position = Vector3(-3.4, 0.3, -5.6)
	tmp_b2.hp = 100
	tmp_b2.move_speed = 0.0
	tmp_b2.cooldown = 999.0
	p.global_position = Vector3(-6, 0.3, -4)
	p.velocity = Vector3.ZERO
	for i in 12:
		await physics_frame
	p.repair_shield()
	p.invuln_left = 0.0
	p.hurt_left = 0.0
	p.do_guard(true)
	for i in 8:
		await physics_frame
	check(p.fsm.current_name == "guard", "tempest: guard state entered for the parry")
	face(p, tmp_a.global_position)
	p.guard_age = 0.05
	var res_tmp: String = p.take_damage(1, tmp_a.global_position)
	check(res_tmp == "parried", "tempest: the parry lands")
	var chain_total: int = p.cfg.relic_storm_damage + p.cfg.cinder_disc_chain_fire_damage
	check(tmp_b1.hp == 100 - chain_total and tmp_b2.hp == 100 - chain_total, "tempest counter: parry chains lightning to both bystanders")
	check(tmp_a.hp == 100 and tmp_a.stagger >= 1.0, "tempest counter: the parried attacker is staggered, not chained")
	p.do_guard(false)
	p.invuln_left = 999.0
	tmp_a.queue_free()
	tmp_b1.queue_free()
	tmp_b2.queue_free()
	# Cinder Quake: the plunge leaves burning ground; a
	# bystander standing in it keeps taking fire ticks after
	# the shockwave itself has landed.
	p.armor.tier = 2  # SILVER (the ring is the relic's, not Gold's)
	var cq_a = SkelScene.instantiate()
	root.add_child(cq_a)
	cq_a.global_position = Vector3(6, 0.3, 6)
	cq_a.hp = 200
	cq_a.move_speed = 0.0
	cq_a.cooldown = 999.0
	var cq_b = SkelScene.instantiate()
	root.add_child(cq_b)
	cq_b.global_position = Vector3(6, 0.3, 7.8)
	cq_b.hp = 100
	cq_b.move_speed = 0.0
	cq_b.cooldown = 999.0
	await physics_frame
	p.global_position = cq_a.global_position + Vector3(0, 0.1, 0)
	p.velocity = Vector3.ZERO
	p.plunge_strike()
	var ring_found: bool = false
	for ch in gym.get_children():
		if ch is BurningGroundRing:
			ring_found = true
	check(ring_found, "cinder quake: plunge leaves a burning ground ring")
	# The shockwave's heavy launch throws the bystander — pin
	# it back into the ring so the ticks measure standing in
	# the fire, not the launch arc. The knight steps off the
	# plunge target too: standing on a live enemy's capsule
	# for the whole wait re-triggers mantle/bounce physics
	# and rockets him skyward (probed: vel.y passed 370 and
	# the poisoned fall-peak killed him two segments later).
	cq_b.global_position = Vector3(6, 0.3, 7.8)
	cq_b.velocity = Vector3.ZERO
	cq_b.move_speed = 0.0
	p.global_position = Vector3(6, 0.3, 3.5)
	p.velocity = Vector3.ZERO
	for i in 66:
		await physics_frame
	check(cq_b.hp == 100 - p.cfg.relic_quake_damage - 2 * p.cfg.cinder_quake_tick_damage, "cinder quake: two fire ticks land on the bystander in 1.1 s")
	cq_a.queue_free()
	cq_b.queue_free()
	for ch in gym.get_children():
		if ch is BurningGroundRing:
			ch.queue_free()
	# Bone-burst debris: a skeleton death scatters real bones.
	var vfx = gym.get_node("CombatVfx")
	var bs = SkelScene.instantiate()
	root.add_child(bs)
	bs.global_position = Vector3(3, 0.3, 3)
	await physics_frame
	vfx.hook_enemy(bs)
	bs.take_hit(999, p.global_position, {"heavy": true})
	await physics_frame
	check(vfx._debris.size() >= 6, "bone-burst: skeleton death scatters 6 bone pieces")
	# Frontal hit-arc: behind = clean whiff, front = honest hit.
	var bk = SkelScene.instantiate()
	root.add_child(bk)
	bk.global_position = Vector3(-4, 0.3, -6)
	for i in 3:
		await physics_frame
	p.armor.respawn()
	var tier_full: int = p.armor.tier
	p.global_position = bk.global_position + Vector3(0, 0, 1.2)
	p.velocity = Vector3.ZERO
	p.invuln_left = 0.0
	bk.rotation.y = 0.0
	bk.windup = 0.0
	bk.cur_telegraph = 0.05
	bk.attack_variant = 0
	for i in 12:
		await physics_frame
	check(p.armor.tier == tier_full and p.hurt_left <= 0.0, "frontal arc: player BEHIND the skeleton is not hit")
	p.global_position = bk.global_position + Vector3(0, 0, -1.2)
	p.velocity = Vector3.ZERO
	bk.rotation.y = 0.0
	bk.windup = 0.0
	bk.cur_telegraph = 0.05
	bk.attack_variant = 0
	for i in 12:
		await physics_frame
	check(p.armor.tier < tier_full or p.hurt_left > 0.0, "frontal arc: player IN FRONT is hit")
	p.invuln_left = 999.0
	bk.queue_free()
	# --- Phase C: Glass Ember — the cursed relic ---
	# (Last combat segment on purpose: the curse persists on
	# the shared gym knight for everything after it.)
	# Bought through the shop path: priced by ShrineShop,
	# applied by the offering; the curse clamps armor at once.
	p.armor.tier = ArmorState.Tier.GOLD
	var facts_g: Dictionary = p.shrine_facts()
	check(ShrineShop.can_buy(ShrineShop.GLASS_EMBER, 500, facts_g, p.cfg), "glass ember: offering available before the curse")
	check(p.apply_shrine_offering(ShrineShop.GLASS_EMBER), "glass ember: offering applies through the shop path")
	check(p.relics.has(RelicState.GLASS_EMBER), "glass ember: relic owned")
	check(p.armor.tier == ArmorState.Tier.BOXERS, "glass ember: taking the curse strips armor to EMBER at once")
	check(not ShrineShop.can_buy(ShrineShop.GOLD_ARMOR, 500, p.shrine_facts(), p.cfg), "glass ember: gold armor offering barred while cursed")
	# Tier lock: neither pickups nor shrine restores can raise
	# the tier while the curse holds (spirits never raise armor
	# at all since Part 1 — they bank as soul charges instead).
	p.spirits = 0
	p.add_spirits(200)
	check(p.armor.tier == ArmorState.Tier.BOXERS and p.spirits == p.cfg.soul_weapon_max_charges * p.cfg.spirits_per_soul_charge,
			"glass ember: spirits bank as soul charges only - armor never rises from gains (Part 1)")
	p.upgrade_armor()
	p.restore_armor()
	check(p.armor.tier == ArmorState.Tier.BOXERS, "glass ember: upgrades and shrine restores stay capped")
	# Gains x2 at the add_* choke points.
	p.spirits = 0
	p.add_spirits(10)
	check(p.spirits == int(round(10 * p.cfg.glass_ember_gain_mult)), "glass ember: spirit gains double")
	var gold_before_g: int = p.unbanked_gold
	p.add_gold(10)
	check(p.unbanked_gold == gold_before_g + int(round(10 * p.cfg.glass_ember_gain_mult)), "glass ember: gold gains double")
	# Melee +40%, stacked on the Flameblade multiplier:
	# 10 x 1.5 x 1.4 = 21.
	var ge_skel = SkelScene.instantiate()
	root.add_child(ge_skel)
	ge_skel.global_position = p.global_position + Vector3(1.5, 0, 0)
	ge_skel.hp = 100
	ge_skel.move_speed = 0.0
	ge_skel.cooldown = 999.0
	await physics_frame
	p.combo_step = 0
	face(p, ge_skel.global_position)
	p.perform_swing_hit()
	check(ge_skel.hp == 100 - int(round(p.cfg.combo_damage[0] * p.cfg.relic_flameblade_mult * p.cfg.glass_ember_damage_mult)), "glass ember: melee deals +40% (stacked on flameblade)")
	ge_skel.queue_free()
	# Even respawn obeys the cap.
	PlayerCombat.respawn(p)
	check(p.armor.tier == ArmorState.Tier.BOXERS, "glass ember: respawn returns in EMBER while cursed")
	# Lives: death at 1 life emits game_over (fast path in tests).
	var go_flag: Array = [false]
	p.game_over.connect(func() -> void: go_flag[0] = true)
	p.lives = 1
	PlayerCombat.die(p)
	check(go_flag[0] and p.lives == 0, "lives: death at 1 life emits game_over at 0")
	check(p.death_seq < 0.0, "lives: fast-path death still respawns the knight")
	p.lives = 3
	p.invuln_left = 999.0

	# --- Phase E launch bug: standing on a live enemy's capsule
	# must be stable — no bounce/mantle pinball, no poisoned
	# fall peak, and the landing afterwards is not lethal. ---
	var lt = SkelScene.instantiate()
	root.add_child(lt)
	lt.global_position = Vector3(-4, 0.2, 2)  # FloorA, off-origin
	lt.hp = 5000
	lt.hp_max = 5000
	lt.move_speed = 0.0
	lt.cooldown = 999.0
	lt.windup = -1.0
	await physics_frame
	# Drop the knight onto the capsule and let him settle on it.
	p.global_position = lt.global_position + Vector3(0, 2.6, 0)
	p.velocity = Vector3.ZERO
	for i in 60:
		await physics_frame
		if p.is_on_floor():
			break
	var stand_col = p.get_last_slide_collision()
	check(stand_col != null and stand_col.get_collider() == lt, "launch: knight can stand on an enemy capsule (setup)")
	var lives_idle: int = p.lives
	var tier_idle: int = p.armor.tier
	var peak_idle: float = 0.0
	var max_vy_idle: float = 0.0
	for i in 90:
		await physics_frame
		max_vy_idle = maxf(max_vy_idle, p.velocity.y)
		peak_idle = maxf(peak_idle, p.fall_peak_y)
	check(max_vy_idle < 11.0, "launch: idling on an enemy for 90 frames never launches the knight")
	check(p.lives == lives_idle and p.armor.tier == tier_idle, "launch: idling on an enemy costs no lives or armor")
	check(peak_idle < lt.global_position.y + 3.2, "launch: fall peak stays sane while standing on an enemy")
	# A standing-start "dive" (buffered plunge press + one
	# airborne flicker frame while on the capsule) must LAND on
	# the enemy, not bounce off it.
	var bounce_count: Array = [0]
	p.plunge_bounced.connect(func(_pos: Vector3) -> void: bounce_count[0] += 1)
	p.land()
	p.do_plunge_press()
	p.fsm.transition("aerial", p)
	for i in 40:
		await physics_frame
	check(bounce_count[0] == 0 and p.pogo_chain == 0, "launch: plunge dive starting on the capsule does not bounce")
	check(p.fsm.current_name == "locomotion", "launch: standing-start dive settles back to locomotion")
	# Stepping off to a normal landing is not a lethal fall.
	p.global_position = Vector3(-6.5, 3.0, 2)
	p.velocity = Vector3.ZERO
	for i in 60:
		await physics_frame
		if p.is_on_floor():
			break
	check(p.lives == lives_idle and p.armor.tier == tier_idle, "launch: landing after standing on an enemy is not lethal")
	# Mantle refuses the enemy capsule even when every ray
	# precondition is met (pre-fix this grabbed the capsule top).
	lt.global_position = Vector3(-4, 0.2, 2)
	lt.velocity = Vector3.ZERO
	await physics_frame
	p.global_position = lt.global_position + Vector3(-0.49, 0.98, -0.50)
	p.velocity = Vector3.ZERO
	face(p, lt.global_position)
	for i in 2:
		await physics_frame
	p.get_node("BodyPivot/MantleLow").force_raycast_update()
	p.get_node("BodyPivot/MantleHigh").force_raycast_update()
	p.get_node("BodyPivot/MantleTop").force_raycast_update()
	check(p.get_node("BodyPivot/MantleLow").get_collider() == lt
		and p.get_node("BodyPivot/MantleTop").get_collider() == lt,
		"launch: mantle rays really are on the enemy capsule (setup)")
	var mantle_y_e: float = p.global_position.y
	check(not p.try_mantle() and absf(p.global_position.y - mantle_y_e) < 0.05, "launch: try_mantle refuses an enemy capsule as a ledge")
	# A genuine falling dive onto the same enemy still bounces.
	p.land()
	var lt_hp: int = lt.hp
	p.global_position = lt.global_position + Vector3(0, 2.5, 0)
	p.velocity = Vector3(0, -3, 0)
	p.do_plunge_press()
	var dove: bool = false
	for i in 90:
		await physics_frame
		if bounce_count[0] > 0:
			dove = true
			break
	check(dove and lt.hp < lt_hp and p.pogo_chain >= 1, "launch: a genuine falling plunge still bounces (pogo intact)")
	lt.queue_free()

	# --- Part 3: ground shockwaves are answered by jumping, not rolling ---
	# Dodge i-frames raise the shared invuln_left pool, but the
	# ring only respects post-hit i-frames (hurt_invuln_left).
	# Direct calls pin the damage-path rule; real Warden rings
	# pin the integration. Neutralize every leftover enemy first.
	for e in get_nodes_in_group("enemies"):
		if is_instance_valid(e) and not e.dead:
			e.cooldown = 999.0
			e.windup = -1.0
	var ShockwaveSceneP3 = load("res://src/entities/enemies/shockwave.tscn")
	p.global_position = Vector3(-8, 0.3, 6)
	p.velocity = Vector3.ZERO
	p.hurt_left = 0.0
	p.invuln_left = 0.0
	p.hurt_invuln_left = 0.0
	p.dodge_cooldown_left = 0.0
	p.armor.tier = 2  # SILVER: one landed hit = BOXERS, never death here
	for i in 60:
		await physics_frame
		if p.is_on_floor() and p.fsm.current_name == "locomotion":
			break
	# (d) A normal melee-kind hit during a roll is still dodged.
	face(p, p.global_position + Vector3(5, 0, 0))
	p.do_dodge_press()
	var in_dodge_d: bool = false
	for i in 8:
		await physics_frame
		if p.fsm.current_name == "dodge":
			in_dodge_d = true
			break
	check(in_dodge_d and p.invuln_left > 0.0 and p.hurt_invuln_left <= 0.0, "shockwave seg: roll up with dodge-only i-frames (setup d)")
	check(p.take_damage(1, p.global_position + Vector3(5, 0, 0)) == "immune", "shockwave rule: dodge i-frames still stop a normal melee hit")
	check(p.armor.tier == 2, "shockwave rule: the dodged melee hit costs no armor")
	for i in 60:
		await physics_frame
		if p.fsm.current_name == "locomotion" and p.dodge_cooldown_left <= 0.0:
			break
	p.invuln_left = 0.0
	p.hurt_invuln_left = 0.0
	# (a, direct) The same roll does NOT stop a shockwave-kind hit.
	p.do_dodge_press()
	var in_dodge_a: bool = false
	for i in 8:
		await physics_frame
		if p.fsm.current_name == "dodge":
			in_dodge_a = true
			break
	check(in_dodge_a and p.invuln_left > 0.0 and p.hurt_invuln_left <= 0.0, "shockwave seg: roll up with dodge-only i-frames (setup a)")
	check(p.take_damage(1, p.global_position + Vector3(5, 0, 0), "shockwave") == "hurt", "shockwave rule: a grounded roll does NOT dodge a ground shockwave")
	check(p.armor.tier == 1, "shockwave rule: the ring hit strips a tier through the roll")
	# (c) Post-hit i-frames from that very hit block a second ring.
	check(p.hurt_invuln_left > 0.0, "shockwave seg: the ring hit raised post-hit i-frames (setup c)")
	check(p.take_damage(1, p.global_position + Vector3(5, 0, 0), "shockwave") == "immune", "shockwave rule: post-hit i-frames block a second ring hit (no double-dip)")
	check(p.armor.tier == 1, "shockwave rule: the second ring costs no extra tier")
	# (a, integration) A real Warden ring crossing a grounded roll lands.
	p.armor.tier = 2
	p.global_position = Vector3(-8, 0.3, 6)
	p.velocity = Vector3.ZERO
	p.hurt_left = 0.0
	p.invuln_left = 0.0
	p.hurt_invuln_left = 0.0
	p.dodge_cooldown_left = 0.0
	for i in 60:
		await physics_frame
		if p.is_on_floor() and p.fsm.current_name == "locomotion":
			break
	var ring_center_a: Vector3 = p.global_position + Vector3(2.6, 0, 0)
	var ring_a = ShockwaveSceneP3.instantiate()
	gym.add_child(ring_a)
	ring_a.global_position = ring_center_a
	ring_a.source_pos = ring_center_a
	face(p, ring_center_a)
	p.do_dodge_press()
	var ring_hit: bool = false
	for i in 50:
		await physics_frame
		if p.armor.tier < 2:
			ring_hit = true
			break
	check(ring_hit, "shockwave rule: a real ring crossing a grounded dodge-roll strips a tier")
	if is_instance_valid(ring_a):
		ring_a.queue_free()
	# (b) A jumping player over the same ring takes nothing.
	p.armor.tier = 2
	p.global_position = Vector3(-8, 0.3, 6)
	p.velocity = Vector3.ZERO
	p.hurt_left = 0.0
	p.invuln_left = 0.0
	p.hurt_invuln_left = 0.0
	for i in 60:
		await physics_frame
		if p.is_on_floor() and p.fsm.current_name == "locomotion":
			break
	var ring_center_b: Vector3 = p.global_position + Vector3(1.6, 0, 0)
	var ring_b = ShockwaveSceneP3.instantiate()
	gym.add_child(ring_b)
	ring_b.global_position = ring_center_b
	ring_b.source_pos = ring_center_b
	p.do_jump_press()
	var saw_airborne: bool = false
	for i in 80:
		await physics_frame
		if not p.is_on_floor():
			saw_airborne = true
	check(saw_airborne, "shockwave seg: the jump left the floor (setup b)")
	check(p.armor.tier == 2, "shockwave rule: jumping over the ring takes no damage")
	if is_instance_valid(ring_b):
		ring_b.queue_free()

	# --- Crypt Captain (Part 2): elite keybearer ----------------
	# No boss bar, a deterministic cleave/slam alternation with
	# readable telegraph colors, the Boneguard frontal shield,
	# an unblockable slam with a punish window, and the GateKey
	# drop that magnet-collects on death.
	var cap = load("res://src/entities/enemies/crypt_captain.tscn").instantiate()
	gym.add_child(cap)
	cap.global_position = Vector3(6, 0.3, -6)
	p.invuln_left = 5.0  # the captain must not interrupt the setup
	for i in 30:
		await physics_frame
	check(cap.hp == p.cfg.captain_hp and cap.hp_max == p.cfg.captain_hp, "captain: HP comes from tuning")
	check(not cap.has_signal("boss_died") and cap.get("show_boss_bar") == null, "captain: elite with no boss bar (diegetic tells only)")
	check(cap.get_node_or_null("KeyMount/Key") != null, "captain: the Belfry Key rides on his hip")
	var alt: Array = [cap.pick_attack(), cap.pick_attack(), cap.pick_attack(), cap.pick_attack()]
	check(alt == [0, 1, 0, 1], "captain: attacks alternate cleave, slam, cleave, slam")
	cap.attack_variant = 0
	check(cap.telegraph_color() == p.cfg.telegraph_parryable_color, "captain: cleave telegraphs parryable amber")
	cap.attack_variant = 1
	check(cap.telegraph_color() == p.cfg.telegraph_heavy_color, "captain: slam telegraphs crimson (unblockable)")
	check(cap.telegraph_scale(1) > cap.telegraph_scale(0), "captain: slam windup runs slower than the cleave")
	# Slam recovery = the punish window: the slam's cycle
	# hooks carry it — captain_slam_recovery of back-off where
	# he cannot wind up, the unblockable damage kind, and the
	# tuning lunge. (A live slam through the cycle is exercised
	# in the attack-cycle segment above.)
	check(cap.recover_time(1) >= p.cfg.captain_slam_recovery - 0.01, "captain: slam recovery opens the punish window")
	check(cap.strike_damage_kind(1) == "unblockable" and cap.strike_damage_kind(0) == "", "captain: slam damage kind is unblockable, cleave is normal")
	check(cap.strike_lunge_speed(1) == p.cfg.captain_slam_lunge, "captain: slam lunge speed comes from tuning")
	# Frontal shield: a light sword hit from the front clangs off.
	cap.cooldown = 5.0
	cap.windup = -1.0
	p.hurt_left = 0.0
	p.invuln_left = 0.0
	p.global_position = cap.global_position + Vector3(-1.4, 0.1, 0)
	p.velocity = Vector3.ZERO
	cap.look_at(Vector3(p.global_position.x, cap.global_position.y, p.global_position.z), Vector3.UP)
	face(p, cap.global_position)
	for i in 10:
		await physics_frame
	var cap_hp: int = cap.hp
	await swing_until(p, 26)
	check(cap.hp == cap_hp, "captain: shield blocks a frontal sword hit")
	# The unblockable kind: guarding into a slam still hurts.
	for i in 240:
		await physics_frame
		if not p.shield_in_flight:
			break
	p.do_guard(true)
	for i in 8:
		await physics_frame
	check(p.fsm.current_name == "guard", "captain: guard entered for the unblockable test")
	face(p, cap.global_position)
	p.guard_age = 0.5  # outside the parry window: a block attempt
	var tier_held: int = p.armor.tier
	var res_u: String = p.take_damage(1, cap.global_position, "unblockable")
	check(res_u == "hurt" and p.armor.tier == tier_held - 1, "captain: the crimson slam is unblockable (guard does not save you)")
	p.do_guard(false)
	p.invuln_left = 0.0
	p.hurt_invuln_left = 0.0
	# Kill him from behind — flanking is the honest counter —
	# and the GateKey pops out and magnet-collects.
	check(not p.has_gate_key, "captain: the knight starts without the Belfry Key")
	var flank: Vector3 = cap.global_position + (cap.global_position - p.global_position)
	flank.y = cap.global_position.y
	cap.take_hit(999, flank, {"heavy": true})
	var key_seen: bool = false
	var key_got: bool = false
	for i in 180:
		await physics_frame
		if get_nodes_in_group("gate_key").size() > 0:
			key_seen = true
		if p.has_gate_key:
			key_got = true
			break
	check(key_seen, "captain: death drops the GateKey")
	check(key_got, "gate key magnet-collects and sets has_gate_key")
	check(get_nodes_in_group("gate_key").is_empty(), "gate key is consumed on claim")

	print("---")
	print(total, " checks, ", failures, " failures")
	if failures == 0:
		print("COMBAT PASSED")
		quit(0)
	else:
		print("COMBAT FAILED")
		quit(1)
