class_name PlayerCombat
extends RefCounted
## Combat facade for the player (Phase E split): the attack
## queries live in player_attacks.gd, damage/death/respawn in
## player_damage.gd, and the shield throw stays here. Every
## static delegates, so all existing callers (controller, states,
## boomerang, enemies, tests) keep working untouched.

const ShieldBoomerangScene := preload("res://src/entities/player/shield_boomerang.tscn")

# --- PlayerAttacks delegators ---
static func facing_dir(p) -> Vector3: return PlayerAttacks.facing_dir(p)
static func in_arc(p, target_pos: Vector3, range_m: float, min_dot: float) -> bool: return PlayerAttacks.in_arc(p, target_pos, range_m, min_dot)
static func reward_kill(p, e, spirit_mult: float = 1.0) -> void: PlayerAttacks.reward_kill(p, e, spirit_mult)
static func face_input(p) -> void: PlayerAttacks.face_input(p)
static func snap_to_target(p) -> void: PlayerAttacks.snap_to_target(p)
static func begin_swing_step(p) -> void: PlayerAttacks.begin_swing_step(p)
static func begin_heavy_step(p) -> void: PlayerAttacks.begin_heavy_step(p)
static func perform_heavy_chop(p) -> void: PlayerAttacks.perform_heavy_chop(p)
static func perform_heavy_chop_swept(p, hit_ids: Array, announce: bool) -> void: PlayerAttacks.perform_heavy_chop_swept(p, hit_ids, announce)
static func perform_soul_swing(p) -> void: PlayerAttacks.perform_soul_swing(p)
static func perform_soul_swing_swept(p, hit_ids: Array, announce: bool) -> void: PlayerAttacks.perform_soul_swing_swept(p, hit_ids, announce)
static func perform_spin_slash(p) -> void: PlayerAttacks.perform_spin_slash(p)
static func perform_air_slash(p) -> void: PlayerAttacks.perform_air_slash(p)
static func perform_swing_hit(p) -> void: PlayerAttacks.perform_swing_hit(p)
static func perform_swing_hit_swept(p, hit_ids: Array, announce: bool) -> void: PlayerAttacks.perform_swing_hit_swept(p, hit_ids, announce)
static func plunge_strike(p) -> bool: return PlayerAttacks.plunge_strike(p)

# --- PlayerDamage delegators ---
static func take_damage(p, tiers: int, from_pos: Vector3, kind: String = "") -> String: return PlayerDamage.take_damage(p, tiers, from_pos, kind)
static func die(p) -> void: PlayerDamage.die(p)
static func respawn(p) -> void: PlayerDamage.respawn(p)

## Shield Boomerang launch: spends shield durability (the unified
## bar blocking drains), aims at the lock-on target when one is
## active, else straight along the player's facing.
static func try_throw_shield(p) -> bool:
	# Durability gates the throw - any unbroken shield with bar
	# left may fly (the headless contract allows a second disc
	# out while the first is still flying); the physical state
	# below tracks discs, not permission.
	if not CombatMath.can_throw_shield(p.shield_durability, p.shield_broken):
		return false
	var res: Dictionary = CombatMath.shield_after_throw(p.shield_durability, p.cfg)
	p.shield_durability = float(res["durability"])
	p.shield_time_since_hit = 0.0
	var broke: bool = bool(res["broken"])
	if broke:
		p.shield_broken = true
	p.shield_changed.emit(p.shield_durability, p.shield_broken)
	if broke:
		# Break presentation mirrors the block-break path exactly:
		# shield_blocked(pos, true) is what the audio hooks turn
		# into the shield_break cue, and shield_changed already
		# re-ran the visual refresh (mesh stays off the arm).
		p.shield_blocked.emit(p.global_position, true)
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
	# The return callback belongs to THIS life: if the knight
	# dies and respawns before the disc exits, the respawn has
	# already reset the bookkeeping (and freed the disc), so a
	# stale exit must not decrement the new life's discs.
	var gen: int = p.life_generation
	b.tree_exited.connect(func() -> void:
		if is_instance_valid(p) and p.life_generation == gen:
			p.notify_shield_returned())
	p.shield_thrown.emit()
	return true
