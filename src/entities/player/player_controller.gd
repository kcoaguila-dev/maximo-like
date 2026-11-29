class_name PlayerController
extends CharacterBody3D
## Thin physics/input adapter over the pure core. Combat states (Phase 2)
## register into the same FSM. Tests drive it via the public do_* methods
## and set_move() instead of synthetic Input events.

signal armor_changed(tier: int, hp: int)
signal grim_changed(gauge: float, max_gauge: float)
signal shield_changed(durability: float, broken: bool)
signal spirits_changed(total: int)
signal gold_changed(unbanked: int)
signal died
signal checkpoint_set(pos: Vector3)

const LocomotionStateScript := preload("res://src/entities/player/states/locomotion_state.gd")
const MeleeStateScript := preload("res://src/entities/player/states/melee_combo_state.gd")
const PlungeStateScript := preload("res://src/entities/player/states/plunge_state.gd")
const GuardStateScript := preload("res://src/entities/player/states/shield_guard_state.gd")
const HurtStateScript := preload("res://src/entities/player/states/hurt_grim_state.gd")
const GoldGraveScene := preload("res://src/world/prefabs/gold_grave.tscn")
const AerialStateScript := preload("res://src/entities/player/states/aerial_state.gd")

var cfg: TuningConfig
var armor: ArmorState
var fsm: StateMachine

var move_input: Vector2 = Vector2.ZERO
var guard_held: bool = false
var attack_buffered: bool = false
var plunge_requested: bool = false

var jumps_used: int = 0
var time_since_grounded: float = 99.0
var jump_buffer_age: float = -1.0

var shield_durability: float = 0.0
var shield_broken: bool = false
var grim_gauge: float = 0.0
var grim_active: bool = false
var grim_time_left: float = 0.0
var spirits: int = 0
var unbanked_gold: int = 0
var banked_gold: int = 0
var checkpoint_position: Vector3
var hitstop_left: float = 0.0
var hurt_left: float = 0.0
var combo_step: int = 0
var combo_idle_time: float = 0.0
var shield_time_since_hit: float = 99.0

var input_locked_for_test: bool = false
var _prev_jump: bool = false
var _prev_attack: bool = false
@onready var rig: CameraRig = $CameraRig
@onready var body_pivot: Node3D = $BodyPivot

func _ready() -> void:
	cfg = load("res://config/tuning.tres")
	armor = ArmorState.new(ArmorState.Tier.SILVER)
	shield_durability = cfg.shield_max_durability
	checkpoint_position = global_position
	add_to_group("player")
	armor_changed.connect(func(_tier: int, _hp: int) -> void: _refresh_visual())
	shield_changed.connect(func(_d: float, _b: bool) -> void: _refresh_visual())
	fsm = StateMachine.new()
	fsm.add("locomotion", LocomotionStateScript.new())
	fsm.add("aerial", AerialStateScript.new())
	register_combat_states(fsm)
	fsm.start("locomotion", self)
	_refresh_visual()

func register_combat_states(m: StateMachine) -> void:
	m.add("melee", MeleeStateScript.new())
	m.add("plunge", PlungeStateScript.new())
	m.add("guard", GuardStateScript.new())
	m.add("hurt", HurtStateScript.new())

## Phase 3 art proof: armor sets are toggleable child meshes on the hero.
func _refresh_visual() -> void:
	if body_pivot == null:
		return
	var vis: Node3D = body_pivot.get_node_or_null("Visual")
	if vis == null:
		return
	vis.get_node("GoldSet").visible = armor != null and armor.tier == ArmorState.Tier.GOLD
	vis.get_node("SilverSet").visible = armor != null and armor.tier == ArmorState.Tier.SILVER
	vis.get_node("BoxersSet").visible = armor != null and (armor.tier == ArmorState.Tier.BOXERS or armor.tier == ArmorState.Tier.DEAD)
	vis.get_node("ShieldMesh").visible = not shield_broken

func set_move(v: Vector2) -> void:
	move_input = v

func do_jump_press() -> void:
	jump_buffer_age = 0.0

func do_attack_press() -> void:
	attack_buffered = true

func do_plunge_press() -> void:
	plunge_requested = true

func do_guard(held: bool) -> void:
	guard_held = held

func _poll_real_input() -> void:
	var m: Vector2 = Vector2(
		float(Input.is_physical_key_pressed(KEY_D)) - float(Input.is_physical_key_pressed(KEY_A)),
		float(Input.is_physical_key_pressed(KEY_S)) - float(Input.is_physical_key_pressed(KEY_W)))
	if Input.get_connected_joypads().size() > 0:
		var j: Vector2 = Vector2(Input.get_joy_axis(0, JOY_AXIS_LEFT_X), -Input.get_joy_axis(0, JOY_AXIS_LEFT_Y))
		if j.length() > 0.18:
			m = j
	set_move(m)
	var jump_now: bool = Input.is_physical_key_pressed(KEY_SPACE)
	if jump_now and not _prev_jump:
		do_jump_press()
	_prev_jump = jump_now
	var atk_now: bool = Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT) or Input.is_physical_key_pressed(KEY_J)
	if atk_now and not _prev_attack:
		if not is_on_floor() and Input.is_physical_key_pressed(KEY_S):
			do_plunge_press()
		else:
			do_attack_press()
	_prev_attack = atk_now
	do_guard(Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT) or Input.is_physical_key_pressed(KEY_K))
	if Input.is_physical_key_pressed(KEY_S) and not is_on_floor() and atk_now and not _prev_attack:
		pass
	if Input.is_physical_key_pressed(KEY_L):
		try_trigger_grim()

func _physics_process(delta: float) -> void:
	if not input_locked_for_test:
		_poll_real_input()
	if hitstop_left > 0.0:
		hitstop_left -= delta
		velocity = Vector3.ZERO
		move_and_slide()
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
	if grim_active:
		grim_time_left -= delta
		if grim_time_left <= 0.0:
			grim_active = false
	if hurt_left > 0.0:
		hurt_left -= delta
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
	fsm.update(self, delta)
	move_and_slide()
	_face_movement(delta)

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
	if jumps_used == 0:
		velocity.y = cfg.jump_velocity
	else:
		velocity.y = cfg.jump_velocity * cfg.double_jump_scale
	jumps_used += 1
	return true

func land() -> void:
	jumps_used = 0

## Mantle: low forward ray hits a wall, high ray is clear, top ray finds a
## ledge within MovementMath.can_mantle range -> snap onto it.
func try_mantle() -> bool:
	var low: RayCast3D = $BodyPivot/MantleLow
	var high: RayCast3D = $BodyPivot/MantleHigh
	var top: RayCast3D = $BodyPivot/MantleTop
	if low == null or not low.is_colliding() or high.is_colliding():
		return false
	if not top.is_colliding():
		return false
	var ledge_y: float = top.get_collision_point().y
	var rise: float = ledge_y - global_position.y
	if not MovementMath.can_mantle(rise, cfg):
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
	var target_yaw: float = atan2(-h.x, -h.z)
	body_pivot.rotation.y = CameraMath.step_yaw(body_pivot.rotation.y, target_yaw, 12.0 * delta)

## --- Combat-facing API (implemented fully in Phase 2 states) ---
func try_trigger_grim() -> bool:
	if grim_active or not CombatMath.can_trigger_grim(grim_gauge, cfg):
		return false
	grim_active = true
	grim_time_left = cfg.grim_duration
	grim_gauge = 0.0
	grim_changed.emit(grim_gauge, cfg.grim_max)
	return true

func gain_grim(event: String) -> void:
	if grim_active:
		return
	grim_gauge = CombatMath.grim_after_event(grim_gauge, event, cfg)
	grim_changed.emit(grim_gauge, cfg.grim_max)

func add_spirits(n: int) -> void:
	spirits += n
	spirits_changed.emit(spirits)

func add_gold(n: int) -> void:
	unbanked_gold += n
	gold_changed.emit(unbanked_gold)

func set_checkpoint(pos: Vector3) -> void:
	checkpoint_position = pos
	checkpoint_set.emit(pos)


func _facing_dir() -> Vector3:
	var fwd: Vector3 = -body_pivot.global_transform.basis.z
	fwd.y = 0.0
	return fwd.normalized() if fwd.length() > 0.01 else Vector3.FORWARD

func _in_arc(target_pos: Vector3, range_m: float, min_dot: float) -> bool:
	var to_t: Vector3 = target_pos - global_position
	to_t.y = 0.0
	if to_t.length() > range_m:
		return false
	if to_t.length() < 0.01:
		return true
	return _facing_dir().dot(to_t.normalized()) >= min_dot

func _reward_kill(e) -> void:
	gain_grim("kill")
	add_spirits(int(round(float(e.spirit_value) * armor.spirit_multiplier(cfg))))
	add_gold(e.gold_value)

## Called by MeleeComboState at the active window.
func perform_swing_hit() -> void:
	var damage: int = CombatMath.combo_damage(combo_step, cfg)
	var heavy: bool = combo_step == 2
	var range_m: float = 2.0
	if grim_active:
		damage = 18
		heavy = true
		range_m = 2.6
	var hit_any: bool = false
	for e in get_tree().get_nodes_in_group("enemies"):
		if _in_arc(e.global_position, range_m, 0.2):
			hit_any = true
			if e.take_hit(damage, global_position, {"heavy": heavy, "plunge": false}):
				_reward_kill(e)
	for b in get_tree().get_nodes_in_group("breakable"):
		if _in_arc(b.global_position, range_m, 0.2):
			hit_any = true
			b.take_hit(damage, global_position)
	if hit_any:
		hitstop_left = cfg.hitstop_seconds

## Called by PlungeState each falling frame. Returns true on a bounce.
func plunge_strike() -> bool:
	for e in get_tree().get_nodes_in_group("enemies"):
		var d: Vector3 = e.global_position - global_position
		if Vector2(d.x, d.z).length() < 1.15 and d.y < 0.2 and d.y > -2.4:
			var died_hit: bool = e.take_hit(cfg.plunge_damage, global_position, {"heavy": true, "plunge": true})
			if died_hit:
				_reward_kill(e)
			gain_grim("bounce")
			velocity.y = cfg.plunge_bounce_velocity
			hitstop_left = cfg.hitstop_seconds
			return true
	for b in get_tree().get_nodes_in_group("breakable"):
		var d2: Vector3 = b.global_position - global_position
		if Vector2(d2.x, d2.z).length() < 1.15 and d2.y < 0.2 and d2.y > -2.4:
			b.take_hit(cfg.plunge_damage, global_position)
			velocity.y = cfg.plunge_bounce_velocity
			return true
	return false

## Single damage entry point. Returns "blocked" / "hurt" / "dead" / "immune".
func take_damage(tiers: int, from_pos: Vector3) -> String:
	if grim_active or armor.is_dead() or hurt_left > 0.0 or tiers <= 0:
		return "immune"
	if fsm.current_name == "guard" and not shield_broken:
		var to_atk: Vector3 = from_pos - global_position
		to_atk.y = 0.0
		if to_atk.length() > 0.01 and _facing_dir().dot(to_atk.normalized()) > 0.3:
			var res: Dictionary = CombatMath.shield_after_block(shield_durability, 12.0, cfg)
			shield_durability = float(res["durability"])
			shield_time_since_hit = 0.0
			if bool(res["broken"]):
				shield_broken = true
			shield_changed.emit(shield_durability, shield_broken)
			return "blocked"
	for i in tiers:
		armor.take_damage()
	armor_changed.emit(armor.tier, armor.hp(cfg))
	var away: Vector3 = global_position - from_pos
	away.y = 0.0
	if away.length() > 0.01:
		velocity = away.normalized() * 6.0
	velocity.y = 2.0
	if armor.is_dead():
		_die()
		return "dead"
	hurt_left = 0.28
	fsm.transition("hurt", self)
	return "hurt"

func _die() -> void:
	died.emit()
	var kept: int = CombatMath.gold_kept_on_death(unbanked_gold, cfg)
	var dropped: int = unbanked_gold - kept
	if dropped > 0:
		var grave = GoldGraveScene.instantiate()
		grave.amount = dropped
		get_parent().add_child(grave)
		grave.global_position = global_position
	unbanked_gold = kept
	gold_changed.emit(unbanked_gold)
	armor.respawn()
	armor_changed.emit(armor.tier, armor.hp(cfg))
	global_position = checkpoint_position
	velocity = Vector3.ZERO
	fsm.transition("locomotion", self)

## Shrine banking: unbanked gold becomes safe; dropped-on-death only
## ever applies to what is still unbanked.
func bank_gold() -> void:
	banked_gold += unbanked_gold
	unbanked_gold = 0
	gold_changed.emit(unbanked_gold)

func repair_shield() -> void:
	shield_broken = false
	shield_durability = cfg.shield_max_durability
	shield_changed.emit(shield_durability, shield_broken)
