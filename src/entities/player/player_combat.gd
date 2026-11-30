class_name PlayerCombat
extends RefCounted
## Melee/plunge hit queries and the player's damage/death resolution,
## extracted from player_controller.gd (CONTROL_DOC file-size cap).
## All functions take the player (`p`) explicitly; the controller keeps
## one-line delegators so existing callers/tests are untouched.

const GoldGraveScene := preload("res://src/world/prefabs/gold_grave.tscn")
const ShieldBoomerangScene := preload("res://src/entities/player/shield_boomerang.tscn")

static func facing_dir(p) -> Vector3:
	var fwd: Vector3 = -p.body_pivot.global_transform.basis.z
	fwd.y = 0.0
	return fwd.normalized() if fwd.length() > 0.01 else Vector3.FORWARD

static func in_arc(p, target_pos: Vector3, range_m: float, min_dot: float) -> bool:
	var to_t: Vector3 = target_pos - p.global_position
	to_t.y = 0.0
	if to_t.length() > range_m:
		return false
	if to_t.length() < 0.01:
		return true
	return facing_dir(p).dot(to_t.normalized()) >= min_dot

static func reward_kill(p, e, spirit_mult: float = 1.0) -> void:
	p.gain_throw_charge("kill")
	p.add_spirits(int(round(float(e.spirit_value) * p.armor.spirit_multiplier(p.cfg) * spirit_mult)))
	p.add_gold(e.gold_value)

## Attack intent first: if the player is actively pushing a
## direction, the knight faces THAT way instantly at swing
## start — an attack always goes where you push, never toward
## wherever the model's turn lag or a bystander enemy points.
static func face_input(p) -> void:
	if p.rig == null:
		return
	if p.move_input.length() > 0.3:
		var w: Vector3 = p.rig.wish_direction(p.move_input)
		if w.length() > 0.01:
			p.body_pivot.rotation.y = atan2(-w.x, -w.z)
	else:
		# No direction held (mouse play: stand and click) — face
		# where the CAMERA looks. The model's capped turn rate
		# otherwise leaves the swing pointing wherever it had
		# reached, and the step impulse lunges that way.
		p.body_pivot.rotation.y = p.rig.yaw

## Shared swing-start facing snap: lock-on target, else the
## nearest living enemy in a TIGHT frontal cone (magnetism
## refines an attack; it must never hijack one sideways).
static func snap_to_target(p) -> void:
	var target: Node3D = null
	if p.rig and p.rig.lock_target and is_instance_valid(p.rig.lock_target):
		target = p.rig.lock_target
	else:
		var best_d: float = 3.0
		for e in p.get_tree().get_nodes_in_group("enemies"):
			if e.dead:
				continue
			var d: float = p.global_position.distance_to(e.global_position)
			if d < best_d and in_arc(p, e.global_position, 3.0, 0.5):
				best_d = d
				target = e
	if target != null:
		var to_t: Vector3 = target.global_position - p.global_position
		to_t.y = 0.0
		if to_t.length() > 0.01:
			p.body_pivot.rotation.y = atan2(-to_t.x, -to_t.z)

## Swing start (combo enter + every chain): snap the facing and
## step INTO the swing with the per-step forward impulse.
static func begin_swing_step(p) -> void:
	face_input(p)
	snap_to_target(p)
	var idx: int = mini(p.combo_step, p.cfg.combo_step_impulses.size() - 1)
	var f: Vector3 = facing_dir(p)
	p.velocity.x += f.x * p.cfg.combo_step_impulses[idx]
	p.velocity.z += f.z * p.cfg.combo_step_impulses[idx]

## Heavy Chop start: same snap, one strong committed lunge.
static func begin_heavy_step(p) -> void:
	face_input(p)
	snap_to_target(p)
	var f: Vector3 = facing_dir(p)
	p.velocity.x += f.x * p.cfg.heavy_chop_impulse
	p.velocity.z += f.z * p.cfg.heavy_chop_impulse

## Dual-sided hitstop (Phase B): every enemy a hit connected
## with freezes for exactly the duration the player just took.
static func _freeze_hit_enemies(p, hit_enemies: Array) -> void:
	for e in hit_enemies:
		if is_instance_valid(e) and e.has_method("apply_hitstop"):
			e.apply_hitstop(p.hitstop_left)

## Grounded Heavy Overhead Chop: heavy damage in a frontal arc.
## Heavy opts mean it cracks Boneguard shields, pierces the
## Warden's guarded neutral, and launches standard enemies (the
## base heavy-hit path). Gold armor adds the finisher bonus.
## hit_landed(heavy) drives the medium camera shake + overhead arc.
## The direct call resolves the whole chop at once (tests); the
## swept variant runs per-frame inside the active window with a
## per-swing hit set (HeavyChopState).
## Phase D presentation hook: when a melee path connected while
## the Flameblade multiplier is live, tell VFX (amber flash)
## without VFX ever reading relic state.
static func _emit_flame_hit(p, hit_any: bool) -> void:
	if hit_any and PlayerRelics.flame_mult(p) > 1.0:
		p.flame_hit_landed.emit(p.global_position + Vector3(0, 1.2, 0))

static func perform_heavy_chop(p) -> void:
	_perform_chop(p, [], true)

static func perform_heavy_chop_swept(p, hit_ids: Array, announce: bool) -> void:
	_perform_chop(p, hit_ids, announce)

static func _perform_chop(p, hit_ids: Array, announce: bool) -> void:
	if announce:
		p.swing_performed.emit(2)
	var damage: int = p.cfg.heavy_chop_damage
	if p.armor.tier == ArmorState.Tier.GOLD:
		damage += p.cfg.gold_finisher_bonus_damage
	damage = PlayerRelics.apply_melee(p, damage)
	var hit_any: bool = false
	var killed: bool = false
	var hit_enemies: Array = []
	for e in p.get_tree().get_nodes_in_group("enemies"):
		if hit_ids.has(e.get_instance_id()):
			continue
		if in_arc(p, e.global_position, p.cfg.heavy_chop_range, 0.2) and absf(e.global_position.y - p.global_position.y) <= 2.0:
			hit_ids.append(e.get_instance_id())
			hit_any = true
			hit_enemies.append(e)
			p.hit_landed.emit(e.global_position, true, false)
			if e.take_hit(damage, p.global_position, {"heavy": true, "plunge": false, "melee": true}):
				killed = true
				reward_kill(p, e)
	for b in p.get_tree().get_nodes_in_group("breakable"):
		if hit_ids.has(b.get_instance_id()):
			continue
		if in_arc(p, b.global_position, p.cfg.heavy_chop_range, 0.2):
			hit_ids.append(b.get_instance_id())
			hit_any = true
			p.hit_landed.emit(b.global_position, true, false)
			b.take_hit(damage, p.global_position, {"heavy": true, "plunge": false})
	if hit_any:
		# Killing blows bite harder: 1.5x hitstop on the finisher.
		p.hitstop_left = p.cfg.hitstop_seconds * 2.5 * (1.5 if killed else 1.0)
		_freeze_hit_enemies(p, hit_enemies)
		_emit_flame_hit(p, hit_any)

## 360-degree Spin-Slash out of a dodge-roll: heavy damage to every
## enemy and breakable inside spin_slash_radius, facing irrelevant.
static func perform_spin_slash(p) -> void:
	p.swing_performed.emit(2)
	var damage: int = PlayerRelics.apply_melee(p, p.cfg.spin_slash_damage)
	var hit_any: bool = false
	var killed: bool = false
	var hit_enemies: Array = []
	for e in p.get_tree().get_nodes_in_group("enemies"):
		var d: Vector3 = e.global_position - p.global_position
		d.y = 0.0
		if d.length() <= p.cfg.spin_slash_radius:
			hit_any = true
			hit_enemies.append(e)
			p.hit_landed.emit(e.global_position, true, false)
			if e.take_hit(damage, p.global_position, {"heavy": true, "plunge": false}):
				killed = true
				reward_kill(p, e)
	for b in p.get_tree().get_nodes_in_group("breakable"):
		var d2: Vector3 = b.global_position - p.global_position
		d2.y = 0.0
		if d2.length() <= p.cfg.spin_slash_radius:
			hit_any = true
			p.hit_landed.emit(b.global_position, true, false)
			b.take_hit(damage, p.global_position, {"heavy": true, "plunge": false})
	if hit_any:
		p.hitstop_left = p.cfg.hitstop_seconds * (1.5 if killed else 1.0)
		_freeze_hit_enemies(p, hit_enemies)
		_emit_flame_hit(p, hit_any)
	p.spin_slash_performed.emit(p.global_position)

## Mid-air horizontal slash (once per jump, while rising): a frontal
## arc at air_slash_damage; hang-time is granted by the aerial state.
static func perform_air_slash(p) -> void:
	p.swing_performed.emit(0)
	var damage: int = PlayerRelics.apply_melee(p, p.cfg.air_slash_damage)
	var hit_any: bool = false
	var killed: bool = false
	var hit_enemies: Array = []
	for e in p.get_tree().get_nodes_in_group("enemies"):
		if in_arc(p, e.global_position, 2.2, 0.2) and absf(e.global_position.y - p.global_position.y) <= 2.0:
			hit_any = true
			hit_enemies.append(e)
			p.hit_landed.emit(e.global_position, false, false)
			if e.take_hit(damage, p.global_position, {"heavy": false, "plunge": false, "air": true}):
				killed = true
				reward_kill(p, e)
	for b in p.get_tree().get_nodes_in_group("breakable"):
		if in_arc(p, b.global_position, 2.2, 0.2):
			hit_any = true
			p.hit_landed.emit(b.global_position, false, false)
			b.take_hit(damage, p.global_position, {"heavy": false, "plunge": false})
	if hit_any:
		p.hitstop_left = p.cfg.hitstop_seconds * (1.5 if killed else 1.0)
		_freeze_hit_enemies(p, hit_enemies)
		_emit_flame_hit(p, hit_any)

## One combo swing. The direct call resolves the whole swing at
## once (tests and one-shot callers); the swept variant is called
## per physics frame inside the step's active window by
## MeleeComboState, with a per-swing hit set so one swing still
## hits each target exactly once. `announce` gates the
## swing_performed signal (VFX arc + swing cue) to once per swing.
static func perform_swing_hit(p) -> void:
	_perform_swing(p, [], true)

static func perform_swing_hit_swept(p, hit_ids: Array, announce: bool) -> void:
	_perform_swing(p, hit_ids, announce)

static func _perform_swing(p, hit_ids: Array, announce: bool) -> void:
	if announce:
		p.swing_performed.emit(p.combo_step)
	var damage: int = CombatMath.combo_damage(p.combo_step, p.cfg)
	var heavy: bool = p.combo_step == 2
	var step: int = clampi(p.combo_step, 0, p.cfg.combo_ranges.size() - 1)
	var range_m: float = p.cfg.combo_ranges[step]
	# Gold Armor Flame Finisher: combo hit 3 burns hotter and reaches farther.
	if p.armor.tier == ArmorState.Tier.GOLD and p.combo_step == 2:
		damage += p.cfg.gold_finisher_bonus_damage
		range_m += p.cfg.gold_finisher_range_bonus
	damage = PlayerRelics.apply_melee(p, damage)
	var hit_any: bool = false
	var killed: bool = false
	var hit_enemies: Array = []
	for e in p.get_tree().get_nodes_in_group("enemies"):
		if hit_ids.has(e.get_instance_id()):
			continue
		if in_arc(p, e.global_position, range_m, 0.2) and absf(e.global_position.y - p.global_position.y) <= 2.0:
			hit_ids.append(e.get_instance_id())
			hit_any = true
			hit_enemies.append(e)
			p.hit_landed.emit(e.global_position, heavy, false)
			if e.take_hit(damage, p.global_position, {"heavy": heavy, "plunge": false, "melee": true}):
				killed = true
				reward_kill(p, e)
	for b in p.get_tree().get_nodes_in_group("breakable"):
		if hit_ids.has(b.get_instance_id()):
			continue
		if in_arc(p, b.global_position, range_m, 0.2):
			hit_ids.append(b.get_instance_id())
			hit_any = true
			p.hit_landed.emit(b.global_position, heavy, false)
			b.take_hit(damage, p.global_position, {"heavy": heavy, "plunge": false})
	if hit_any:
		p.hitstop_left = p.cfg.hitstop_seconds * (1.5 if killed else 1.0)
		_freeze_hit_enemies(p, hit_enemies)
		_emit_flame_hit(p, hit_any)

static func plunge_strike(p) -> bool:
	for e in p.get_tree().get_nodes_in_group("enemies"):
		var d: Vector3 = e.global_position - p.global_position
		if Vector2(d.x, d.z).length() < 1.15 and d.y < 0.2 and d.y > -2.4:
			# Pogo chain: consecutive bounces escalate damage + spirit reward.
			p.pogo_chain += 1
			var mult: float = CombatMath.pogo_multiplier(p.pogo_chain, p.cfg)
			var dmg: int = PlayerRelics.apply_melee(p, int(round(float(p.cfg.plunge_damage) * mult)))
			p.hit_landed.emit(e.global_position, true, true)
			_emit_flame_hit(p, true)
			var killed_p: bool = e.take_hit(dmg, p.global_position, {"heavy": true, "plunge": true})
			if killed_p:
				reward_kill(p, e, mult)
			p.plunge_bounced.emit(e.global_position)
			p.gain_throw_charge("bounce")
			p.velocity.y = p.cfg.plunge_bounce_velocity
			p.hitstop_left = p.cfg.hitstop_seconds * (1.5 if killed_p else 1.0)
			if e.has_method("apply_hitstop"):
				e.apply_hitstop(p.hitstop_left)
			PlayerGold.gold_shockwave(p, e)
			PlayerRelics.quake_shockwave(p, e)
			return true
	for b in p.get_tree().get_nodes_in_group("breakable"):
		var d2: Vector3 = b.global_position - p.global_position
		if Vector2(d2.x, d2.z).length() < 1.15 and d2.y < 0.2 and d2.y > -2.4:
			b.take_hit(PlayerRelics.apply_melee(p, p.cfg.plunge_damage), p.global_position, {"heavy": true, "plunge": true})
			p.velocity.y = p.cfg.plunge_bounce_velocity
			PlayerGold.gold_shockwave(p, b)
			PlayerRelics.quake_shockwave(p, b)
			return true
	return false

## Returns "parried" / "blocked" / "hurt" / "dead" / "immune".
static func take_damage(p, tiers: int, from_pos: Vector3) -> String:
	if p.armor.is_dead() or p.invuln_left > 0.0 or tiers <= 0:
		return "immune"
	if p.fsm.current_name == "guard" and not p.shield_broken and not p.shield_in_flight:
		var to_atk: Vector3 = from_pos - p.global_position
		to_atk.y = 0.0
		if to_atk.length() > 0.01 and facing_dir(p).dot(to_atk.normalized()) > 0.3:
			if p.guard_age <= p.cfg.parry_window_seconds:
				# Perfect Parry: no durability lost, attacker staggered
				# (windup cancelled), +0.5 boomerang charge, hitstop snap.
				p.hitstop_left = 0.08
				p.gain_throw_charge("bounce")
				for e in p.get_tree().get_nodes_in_group("enemies"):
					if not e.dead and e.global_position.distance_to(from_pos) <= 3.2:
						e.apply_stagger(p.cfg.parry_stagger_seconds)
				p.shield_blocked.emit(p.global_position, false)
				p.parry_landed.emit(p.global_position)
				# Tempest Counter synergy: the perfect parry
				# answers with free chain lightning.
				PlayerRelics.tempest_counter(p, from_pos)
				return "parried"
			var res: Dictionary = CombatMath.shield_after_block(p.shield_durability, 12.0, p.cfg)
			p.shield_durability = float(res["durability"])
			p.shield_time_since_hit = 0.0
			if bool(res["broken"]):
				p.shield_broken = true
			p.shield_changed.emit(p.shield_durability, p.shield_broken)
			p.shield_blocked.emit(p.global_position, p.shield_broken)
			return "blocked"
	for i in tiers:
		p.armor.take_damage()
	p.armor_changed.emit(p.armor.tier, p.armor.hp(p.cfg))
	var away: Vector3 = p.global_position - from_pos
	away.y = 0.0
	if away.length() > 0.01:
		p.velocity = away.normalized() * 6.0
	p.velocity.y = 2.0
	if p.armor.is_dead():
		die(p)
		return "dead"
	p.hurt_left = p.cfg.hurt_stun_seconds
	p.invuln_left = p.cfg.post_hit_invuln_seconds
	p.fsm.transition("hurt", p)
	return "hurt"

## Shield Boomerang launch: spends one full charge, aims at the lock-on
## target when one is active, else straight along the player's facing.
static func try_throw_shield(p) -> bool:
	# Charges gate the throw (the headless contract allows a
	# second disc out while the first is still flying); the
	# physical state below tracks discs, not permission.
	if not CombatMath.can_throw_shield(p.throw_charges, p.shield_broken):
		return false
	p.throw_charges -= 1.0
	p.throw_charges_changed.emit(p.throw_charges, p.cfg.throw_max_charges)
	var dir: Vector3 = facing_dir(p)
	if p.rig and p.rig.lock_target and is_instance_valid(p.rig.lock_target):
		var to_t: Vector3 = p.rig.lock_target.global_position - p.global_position
		to_t.y = 0.0
		if to_t.length() > 0.01:
			dir = to_t.normalized()
	var b = ShieldBoomerangScene.instantiate()
	p.get_parent().add_child(b)
	b.global_position = p.global_position + Vector3(0, 1.2, 0) + dir * 0.6
	b.launch(p, dir)
	# Mid-air throw (Phase C): the throw buys hang-time — a
	# falling knight is lifted to the hang velocity, never
	# dragged down by it. Ground throws are untouched.
	if not p.is_on_floor():
		p.velocity.y = maxf(p.velocity.y, p.cfg.throw_air_hang_velocity)
	# The shield physically leaves the arm until the disc comes
	# home - every exit path (catch, lifetime, scene teardown)
	# funnels through tree_exited. With two discs out, the arm
	# stays empty until the LAST one returns.
	p.shield_discs_out += 1
	p.shield_in_flight = true
	var sm: Node3D = p.get_node_or_null("BodyPivot/Visual/ShieldMesh") as Node3D
	if sm != null:
		sm.visible = false
	b.tree_exited.connect(func() -> void:
		if is_instance_valid(p):
			p.notify_shield_returned())
	p.shield_thrown.emit()
	return true

static func die(p) -> void:
	# The void net and hazard basins call die() every frame while
	# the player is out of bounds — the sequence guard makes the
	# death fire exactly once.
	if p.death_seq >= 0.0:
		return
	p.died.emit()
	var kept: int = CombatMath.gold_kept_on_death(p.unbanked_gold, p.cfg)
	var dropped: int = p.unbanked_gold - kept
	if dropped > 0:
		var grave = GoldGraveScene.instantiate()
		grave.amount = dropped
		p.get_parent().add_child(grave)
		# Fair stakes (CONTROL_DOC #7): the grave must be reclaimable.
		# A death in acid or the void drops it on the last safe ground.
		var grave_pos: Vector3 = p.global_position
		if p.global_position.y < -2.6 or not p.is_on_floor():
			grave_pos = p.last_safe_ground_pos
		grave.global_position = grave_pos
	p.unbanked_gold = kept
	p.gold_changed.emit(p.unbanked_gold)
	p.lives -= 1
	p.lives_changed.emit(p.lives, p.cfg.max_lives)
	p.death_begun.emit(dropped)
	# Headless suites and test-locked players keep the original
	# instant respawn (and still hear game_over at 0 lives) so the
	# death tests stay fast and deterministic.
	var fast: bool = p.input_locked_for_test or DisplayServer.get_name() == "headless"
	if fast:
		if p.lives == 0:
			p.game_over.emit()
		respawn(p)
		p.fsm.transition("locomotion", p)
		return
	# Dramatic path: the corpse stays where it fell (Death_A via
	# the died signal, toll + fade via HUD/audio hooks) and
	# DeadState completes the shrine respawn at ~1.4 s.
	p.death_seq = 0.0
	p.invuln_left = 999.0
	p.velocity.x = 0.0
	p.velocity.z = 0.0
	if p.lives <= 0:
		p.game_over_active = true
		p.game_over.emit()
	p.fsm.transition("dead", p)

## The shrine respawn itself: Silver armor, checkpoint, i-frames.
## Split from die() so the dramatic sequence can defer it; the
## caller owns the FSM transition back to locomotion.
static func respawn(p) -> void:
	p.death_seq = -1.0
	# The lethal-fall peak belongs to the life that fell; a
	# respawn starts a fresh stretch at the checkpoint's height
	# (a stale peak once killed a knight on his first landing
	# after respawning - the fall tests caught it).
	p.fall_peak_y = p.checkpoint_position.y
	# A shield thrown by the previous life never comes home to
	# this one - the arm is whole again at the checkpoint.
	p.shield_discs_out = 0
	p.shield_in_flight = false
	var sm: Node3D = p.get_node_or_null("BodyPivot/Visual/ShieldMesh") as Node3D
	if sm != null:
		sm.visible = true
	p.armor.respawn()
	p.armor_changed.emit(p.armor.tier, p.armor.hp(p.cfg))
	p.invuln_left = p.cfg.post_hit_invuln_seconds
	p.global_position = p.checkpoint_position
	p.velocity = Vector3.ZERO
	p.respawned.emit()
