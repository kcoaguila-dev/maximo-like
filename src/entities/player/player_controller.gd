class_name PlayerController
extends CharacterBody3D
## Thin physics adapter over the pure core. Input lives in player_input.gd,
## hit queries and damage in player_combat.gd, rules in src/core/.
## Tests drive the public do_* methods instead of synthetic Input events.

signal armor_changed(tier: int, hp: int)
signal throw_charges_changed(charges: float, max_charges: int)
signal shield_thrown
signal shield_changed(durability: float, broken: bool)
signal spirits_changed(total: int)
signal gold_changed(unbanked: int)
signal died
signal checkpoint_set(pos: Vector3)
# Combat feedback (Phase 5): audio/VFX/shake subscribe; gameplay never listens.
signal swing_performed(combo_step: int)
signal hit_landed(world_pos: Vector3, heavy: bool, is_plunge: bool)
signal plunge_bounced(world_pos: Vector3)
signal shield_blocked(world_pos: Vector3, broken: bool)
signal parry_landed(world_pos: Vector3)
signal spin_slash_performed(world_pos: Vector3)

const LocomotionStateScript := preload("res://src/entities/player/states/locomotion_state.gd")
const AerialStateScript := preload("res://src/entities/player/states/aerial_state.gd")
const MeleeStateScript := preload("res://src/entities/player/states/melee_combo_state.gd")
const HeavyChopStateScript := preload("res://src/entities/player/states/heavy_chop_state.gd")
const PlungeStateScript := preload("res://src/entities/player/states/plunge_state.gd")
const GuardStateScript := preload("res://src/entities/player/states/shield_guard_state.gd")
const DodgeStateScript := preload("res://src/entities/player/states/dodge_state.gd")
const HurtStateScript := preload("res://src/entities/player/states/hurt_grim_state.gd")

var cfg: TuningConfig
var armor: ArmorState
var fsm: StateMachine
var input_handler: PlayerInput = PlayerInput.new()

var move_input: Vector2 = Vector2.ZERO
var guard_held: bool = false
var attack_buffered: bool = false
var heavy_buffered: bool = false
var plunge_requested: bool = false
var jumps_used: int = 0
var time_since_grounded: float = 99.0
var jump_buffer_age: float = -1.0
var shield_durability: float = 0.0
var shield_broken: bool = false
var shield_time_since_hit: float = 99.0
var throw_charges: float = 0.0
var pogo_chain: int = 0
var spirits: int = 0
var unbanked_gold: int = 0
var banked_gold: int = 0
var checkpoint_position: Vector3
var last_safe_ground_pos: Vector3
var hitstop_left: float = 0.0
var guard_age: float = 0.0
var dodge_buffered: bool = false
var dodge_cooldown_left: float = 0.0
var air_slash_used: bool = false
var hurt_left: float = 0.0
var invuln_left: float = 0.0
var combo_step: int = 0
var combo_idle_time: float = 0.0
var input_locked_for_test: bool = false

@onready var rig: CameraRig = $CameraRig
@onready var body_pivot: Node3D = $BodyPivot

func _ready() -> void:
	cfg = load("res://config/tuning.tres")
	armor = ArmorState.new(ArmorState.Tier.SILVER)
	shield_durability = cfg.shield_max_durability
	checkpoint_position = global_position
	last_safe_ground_pos = global_position
	add_to_group("player")
	armor_changed.connect(func(_t: int, _h: int) -> void: _refresh_visual())
	plunge_bounced.connect(func(_pos: Vector3) -> void: air_slash_used = false)
	shield_changed.connect(func(_d: float, _b: bool) -> void: _refresh_visual())
	fsm = StateMachine.new()
	fsm.add("locomotion", LocomotionStateScript.new())
	fsm.add("aerial", AerialStateScript.new())
	fsm.add("melee", MeleeStateScript.new())
	fsm.add("heavy_chop", HeavyChopStateScript.new())
	fsm.add("plunge", PlungeStateScript.new())
	fsm.add("guard", GuardStateScript.new())
	fsm.add("dodge", DodgeStateScript.new())
	fsm.add("hurt", HurtStateScript.new())
	fsm.start("locomotion", self)
	_refresh_visual()

## Armor sets + shield mesh follow state (Phase 3 visuals).
func _refresh_visual() -> void:
	if body_pivot == null or armor == null:
		return
	var vis: Node3D = body_pivot.get_node_or_null("Visual")
	if vis == null:
		return
	vis.get_node("GoldSet").visible = armor.tier == ArmorState.Tier.GOLD
	vis.get_node("SilverSet").visible = armor.tier == ArmorState.Tier.SILVER
	vis.get_node("BoxersSet").visible = armor.tier == ArmorState.Tier.BOXERS or armor.tier == ArmorState.Tier.DEAD
	vis.get_node("ShieldMesh").visible = not shield_broken

func set_move(v: Vector2) -> void: move_input = v
func do_jump_press() -> void: jump_buffer_age = 0.0
func do_attack_press() -> void: attack_buffered = true
func do_heavy_attack_press() -> void: heavy_buffered = true
func do_plunge_press() -> void: plunge_requested = true
func do_guard(held: bool) -> void: guard_held = held
func do_dodge_press() -> void: dodge_buffered = true

func toggle_lock_on() -> void:
	if rig.lock_target and is_instance_valid(rig.lock_target):
		rig.lock_target = null
		return
	var best: Node3D = null
	var best_d: float = 20.0
	for e in get_tree().get_nodes_in_group("enemies"):
		var d: float = global_position.distance_to(e.global_position)
		if d < best_d:
			best_d = d
			best = e
	if best == null:
		for n in get_tree().get_nodes_in_group("lockable"):
			var d2: float = global_position.distance_to(n.global_position)
			if d2 < best_d:
				best_d = d2
				best = n
	rig.lock_target = best

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	if event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

func _physics_process(delta: float) -> void:
	# Fall-out-of-world safety net: below y=-20 there is no floor by
	# design anywhere — that is a death + checkpoint respawn, never an
	# endless fall (a seam hole soft-locked a hands-on play run).
	if global_position.y < -20.0:
		PlayerCombat.die(self)
		return
	if not input_locked_for_test:
		input_handler.poll(self, delta)
	# Hitstop freezes the world-step but PRESERVES velocity: the plunge
	# bounce (or any knockback) resumes in full when hitstop expires.
	if hitstop_left > 0.0:
		hitstop_left -= delta
		return
	if is_on_floor():
		time_since_grounded = 0.0
		jumps_used = 0
	else:
		time_since_grounded += delta
	if jump_buffer_age >= 0.0:
		jump_buffer_age += delta
		if jump_buffer_age > cfg.jump_buffer + 0.05:
			jump_buffer_age = -1.0
	if hurt_left > 0.0:
		hurt_left -= delta
	if dodge_cooldown_left > 0.0:
		dodge_cooldown_left -= delta
	_tick_invuln(delta)
	if fsm.current_name != "melee" and combo_step > 0:
		combo_idle_time += delta
		if combo_idle_time > 0.8:
			combo_step = 0
	shield_time_since_hit += delta
	if not shield_broken and shield_durability < cfg.shield_max_durability:
		var reg: float = CombatMath.shield_after_regen(shield_durability, shield_time_since_hit, delta, cfg)
		if reg != shield_durability:
			shield_durability = reg
			shield_changed.emit(shield_durability, shield_broken)
	velocity.y -= cfg.gravity * delta
	if fsm.current_name == "guard":
		guard_age += delta
	else:
		guard_age = 0.0
	fsm.update(self, delta)
	move_and_slide()
	# Anchor for the gold grave: the last solid, non-crumbling ground
	# stood on, so a death in acid or the void never strands the grave.
	if is_on_floor() and get_slide_collision_count() > 0:
		var col := get_last_slide_collision().get_collider() as Node
		if col != null and not col.is_in_group("crumbling"):
			last_safe_ground_pos = global_position
	_face_movement(delta)

## Post-hit i-frames tick independently of the hurt stun, with a ~12 Hz
## visibility blink on the hero visual while they last.
func _tick_invuln(delta: float) -> void:
	if invuln_left > 0.0:
		invuln_left -= delta
		var vis: Node3D = body_pivot.get_node_or_null("Visual") if body_pivot else null
		if vis:
			vis.visible = invuln_left <= 0.0 or int(invuln_left * 12.0) % 2 == 0
	elif body_pivot:
		var vis2: Node3D = body_pivot.get_node_or_null("Visual")
		if vis2 and not vis2.visible:
			vis2.visible = true

func apply_horizontal(delta: float, control: float) -> void:
	var wish: Vector3 = rig.wish_direction(move_input) if rig else Vector3(move_input.x, 0, move_input.y)
	var speed: float = cfg.move_speed * armor.speed_multiplier(cfg) * control
	var accel: float = cfg.acceleration * maxf(control, 0.35)
	var v: Vector3 = MovementMath.approach_horizontal(velocity, wish, speed, accel, delta)
	velocity.x = v.x
	velocity.z = v.z

func consume_jump_if_possible() -> bool:
	if not MovementMath.can_jump(jumps_used, is_on_floor(), time_since_grounded, jump_buffer_age, cfg):
		return false
	jump_buffer_age = -1.0
	velocity.y = cfg.jump_velocity if jumps_used == 0 else cfg.jump_velocity * cfg.double_jump_scale
	jumps_used += 1
	return true

func land() -> void:
	jumps_used = 0
	air_slash_used = false
	pogo_chain = 0  # Pogo chain only survives while airborne.

func try_mantle() -> bool:
	var low: RayCast3D = $BodyPivot/MantleLow
	var high: RayCast3D = $BodyPivot/MantleHigh
	var top: RayCast3D = $BodyPivot/MantleTop
	if low == null or not low.is_colliding() or high.is_colliding():
		return false
	if not top.is_colliding():
		return false
	# Perimeter boundary walls (and their invisible blockers) are never
	# mantleable: the arena edge is a hard seal, not a ledge.
	var low_col := low.get_collider() as Node
	var top_col := top.get_collider() as Node
	if (low_col != null and low_col.is_in_group("perimeter_wall")) or (top_col != null and top_col.is_in_group("perimeter_wall")):
		return false
	var ledge_y: float = top.get_collision_point().y
	if not MovementMath.can_mantle(ledge_y - global_position.y, cfg):
		return false
	var fwd: Vector3 = -body_pivot.global_transform.basis.z
	fwd.y = 0.0
	global_position.y = ledge_y + 0.05
	global_position += fwd.normalized() * 0.55
	velocity = Vector3.ZERO
	jumps_used = 0
	return true

func _face_movement(delta: float) -> void:
	var h: Vector3 = Vector3(velocity.x, 0, velocity.z)
	if h.length() < 0.4:
		return
	body_pivot.rotation.y = CameraMath.step_yaw(body_pivot.rotation.y, atan2(-h.x, -h.z), 12.0 * delta)

## Shield Boomerang (pivot): melee kills and plunge bounces earn throw
## charges; there is no transformation and no invulnerable mode anymore.
func gain_throw_charge(event: String) -> void:
	throw_charges = CombatMath.throw_charge_after_event(throw_charges, event, cfg)
	throw_charges_changed.emit(throw_charges, cfg.throw_max_charges)

func try_throw_shield() -> bool: return PlayerCombat.try_throw_shield(self)

## Spirits bank through the pure auto-reforge: every full threshold
## immediately reforges one armor tier (overflow carries forward).
func add_spirits(n: int) -> void:
	var res: Dictionary = CombatMath.apply_spirits(spirits, n, armor.tier, cfg)
	spirits = int(res["spirits"])
	for i in int(res["upgrades"]):
		armor.upgrade()
	if int(res["upgrades"]) > 0:
		armor_changed.emit(armor.tier, armor.hp(cfg))
	spirits_changed.emit(spirits)

# Gold perk delegator (implementation: player_combat.gd).
func gold_shockwave(skip: Node = null) -> void: PlayerGold.gold_shockwave(self, skip)

func add_gold(n: int) -> void:
	unbanked_gold += n
	gold_changed.emit(unbanked_gold)

func set_checkpoint(pos: Vector3) -> void:
	checkpoint_position = pos
	checkpoint_set.emit(pos)

func bank_gold() -> void:
	banked_gold += unbanked_gold
	unbanked_gold = 0
	gold_changed.emit(unbanked_gold)

## Shrine recovery: restore armor up to the Silver baseline (never
## demotes Gold). Chip damage is no longer permanent until death.
func restore_armor() -> void:
	var before: int = armor.tier
	armor.restore_to_silver()
	if armor.tier != before:
		armor_changed.emit(armor.tier, armor.hp(cfg))

## One-tier armor upgrade (armor pickup / relic grave / spirit reforge).
func upgrade_armor() -> void:
	var before: int = armor.tier
	armor.upgrade()
	if armor.tier != before:
		armor_changed.emit(armor.tier, armor.hp(cfg))

func repair_shield() -> void:
	shield_broken = false
	shield_durability = cfg.shield_max_durability
	shield_changed.emit(shield_durability, shield_broken)

# Combat delegators (implementation: player_combat.gd).
func perform_swing_hit() -> void: PlayerCombat.perform_swing_hit(self)
func begin_swing_step() -> void: PlayerCombat.begin_swing_step(self)
func perform_heavy_chop() -> void: PlayerCombat.perform_heavy_chop(self)
func begin_heavy_step() -> void: PlayerCombat.begin_heavy_step(self)
func perform_spin_slash() -> void: PlayerCombat.perform_spin_slash(self)
func perform_air_slash() -> void: PlayerCombat.perform_air_slash(self)
func plunge_strike() -> bool: return PlayerCombat.plunge_strike(self)
func take_damage(tiers: int, from_pos: Vector3) -> String:
	var res: String = PlayerCombat.take_damage(self, tiers, from_pos)
	# Controller rumble: damage thumps, a parry snaps, a block knocks.
	match res:
		"hurt":
			_rumble(0.3, 0.85, 0.30)
		"dead":
			_rumble(0.6, 1.0, 0.5)
		"parried":
			_rumble(0.55, 0.15, 0.12)
		"blocked":
			_rumble(0.25, 0.5, 0.15)
	return res

func _rumble(weak: float, strong: float, dur: float) -> void:
	for dev in Input.get_connected_joypads():
		Input.start_joy_vibration(dev, weak, strong, dur)
