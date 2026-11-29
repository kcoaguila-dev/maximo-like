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
var checkpoint_position: Vector3
var hitstop_left: float = 0.0
var hurt_left: float = 0.0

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
	fsm = StateMachine.new()
	fsm.add("locomotion", LocomotionStateScript.new())
	fsm.add("aerial", AerialStateScript.new())
	register_combat_states(fsm)
	fsm.start("locomotion", self)

## Phase 2 hook: combat states register here (overridden by combat build).
func register_combat_states(_fsm: StateMachine) -> void:
	pass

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
