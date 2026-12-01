class_name PlayerAttacks
extends RefCounted
## Attack-side hit queries for the player (Phase E split of
## player_combat.gd): facing/arc helpers, swing + chop + spin +
## air-slash resolution (instant and swept variants), the plunge
## strike, and kill credit. PlayerCombat keeps one-line
## delegators so existing callers are untouched.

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
	p.restore_shield(p.cfg.shield_kill_restore)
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

## Soul Weapon swing (Part 1): one committed two-handed cleave
## while the soul stance is drawn. Damage/range/arc come from
## the equipped weapon (ArsenalState stats over the Heavy Chop
## base); every soul swing is a heavy hit (guard-break), and
## the Soul Greatsword shatters Boneguard shields outright.
## The charge itself is spent by SoulSwingState.enter — this
## query only resolves hits. Direct + swept variants, like the
## chop, so tests can resolve a whole swing at once.
static func perform_soul_swing(p) -> void:
	_perform_soul_swing(p, [], true)

static func perform_soul_swing_swept(p, hit_ids: Array, announce: bool) -> void:
	_perform_soul_swing(p, hit_ids, announce)

static func _perform_soul_swing(p, hit_ids: Array, announce: bool) -> void:
	if announce:
		p.swing_performed.emit(2)
	var stats: Dictionary = p.arsenal.weapon_stats(p.arsenal.equipped, p.cfg)
	var damage: int = int(round(float(p.cfg.heavy_chop_damage) * float(stats["damage_mult"])))
	damage = PlayerRelics.apply_melee(p, damage)
	var range_m: float = p.cfg.heavy_chop_range + float(stats["range_bonus"])
	var min_dot: float = float(stats["min_dot"])
	var opts: Dictionary = {"heavy": true, "plunge": false, "melee": true, "soul": true}
	if bool(stats["shatter"]):
		opts["shatter"] = true
	var hit_any: bool = false
	var killed: bool = false
	var hit_enemies: Array = []
	for e in p.get_tree().get_nodes_in_group("enemies"):
		if hit_ids.has(e.get_instance_id()):
			continue
		if in_arc(p, e.global_position, range_m, min_dot) and absf(e.global_position.y - p.global_position.y) <= 2.0:
			hit_ids.append(e.get_instance_id())
			hit_any = true
			hit_enemies.append(e)
			p.hit_landed.emit(e.global_position, true, false)
			if e.take_hit(damage, p.global_position, opts):
				killed = true
				reward_kill(p, e)
	for b in p.get_tree().get_nodes_in_group("breakable"):
		if hit_ids.has(b.get_instance_id()):
			continue
		if in_arc(p, b.global_position, range_m, min_dot):
			hit_ids.append(b.get_instance_id())
			hit_any = true
			p.hit_landed.emit(b.global_position, true, false)
			b.take_hit(damage, p.global_position, opts)
	if hit_any:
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
