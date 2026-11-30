class_name CameraRig
extends Node3D
## Orbit camera: yaw/pitch on this rig, SpringArm handles wall collision,
## soft lock-on steers yaw toward the target (CameraMath, pure).

var cfg: TuningConfig
var yaw: float = 0.0
var pitch: float = -0.16
var lock_target: Node3D = null
var trauma: float = 0.0
var _last_armor_tier: int = -1
var _manual_look_left: float = 0.0

@onready var spring: SpringArm3D = $SpringArm3D
@onready var cam: Camera3D = $SpringArm3D/Shake/Camera3D

func _ready() -> void:
	cfg = load("res://config/tuning.tres")
	spring.spring_length = cfg.camera_distance
	pitch = cfg.camera_default_pitch
	position.y = cfg.camera_pivot_height
	_connect_shake_sources()

## Trauma shake: add_shake(amount) accumulates (clamped 0..1); _process
## decays it and jitters the camera inside its Shake wrapper, restoring
## Vector3.ZERO exactly when trauma reaches 0.
func add_shake(amount: float) -> void:
	trauma = clampf(trauma + amount, 0.0, 1.0)

func _connect_shake_sources() -> void:
	var p = get_parent()
	if p and p.has_signal("hit_landed"):
		# Rig _ready runs before the player's (children first): armor may
		# not exist yet, so the tier baseline starts unset (-1) if so.
		_last_armor_tier = p.armor.tier if p.armor != null else -1
		p.hit_landed.connect(func(_pos: Vector3, heavy: bool, plunge: bool) -> void:
			add_shake(cfg.shake_medium if (heavy or plunge) else cfg.shake_light))
		p.plunge_bounced.connect(func(_pos: Vector3) -> void: add_shake(cfg.shake_medium))
		p.shield_blocked.connect(func(_pos: Vector3, broken: bool) -> void:
			add_shake(cfg.shake_heavy if broken else cfg.shake_medium))
		p.armor_changed.connect(func(tier: int, _hp: int) -> void:
			if _last_armor_tier >= 0 and tier < _last_armor_tier:
				add_shake(cfg.shake_heavy)
			_last_armor_tier = tier)
	for e in get_tree().get_nodes_in_group("enemies"):
		if e.has_signal("slam_impacted"):
			e.slam_impacted.connect(func(_pos: Vector3) -> void: add_shake(cfg.shake_heavy))

func rotate_by(dx: float, dy: float) -> void:
	_manual_look_left = cfg.camera_auto_align_delay
	yaw -= dx * cfg.camera_sensitivity * 200.0 * 0.01
	pitch = CameraMath.clamp_pitch(pitch + dy * cfg.camera_sensitivity * 200.0 * 0.01, cfg)

func apply_joy_look(look: Vector2, delta: float) -> void:
	if look.length() > 0.05:
		_manual_look_left = cfg.camera_auto_align_delay
	yaw -= look.x * 2.4 * delta
	pitch = CameraMath.clamp_pitch(pitch + look.y * 2.4 * delta, cfg)

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		_manual_look_left = cfg.camera_auto_align_delay
		yaw -= event.relative.x * cfg.camera_sensitivity
		pitch = CameraMath.clamp_pitch(pitch + event.relative.y * cfg.camera_sensitivity, cfg)

func _process(delta: float) -> void:
	if _manual_look_left > 0.0:
		_manual_look_left -= delta
	if lock_target and is_instance_valid(lock_target):
		var desired: float = CameraMath.yaw_toward_point(global_position, lock_target.global_position)
		yaw = CameraMath.step_yaw(yaw, desired, cfg.lockon_turn_rate * delta)
	elif _manual_look_left <= 0.0:
		_auto_align(delta)
	rotation = Vector3(pitch, yaw, 0.0)
	if trauma > 0.0:
		trauma = maxf(trauma - cfg.shake_decay * delta, 0.0)
	if cam:
		if trauma > 0.0:
			var m: float = trauma * trauma * cfg.shake_max_offset
			cam.position = Vector3(randf_range(-m, m), randf_range(-m, m), randf_range(-m, m))
		elif cam.position != Vector3.ZERO:
			cam.position = Vector3.ZERO

## Gentle heroic follow: while the player runs with no manual look and
## no lock-on, ease yaw behind their movement heading. Any mouse/stick
## look sets _manual_look_left and suspends this until it expires.
func _auto_align(delta: float) -> void:
	var p = get_parent()
	if p == null or not (p is CharacterBody3D):
		return
	# An input-comfort feature: under scripted control (the test lock
	# that also suspends input polling) the camera stays deterministic.
	if p.get("input_locked_for_test") == true:
		return
	var h := Vector3(p.velocity.x, 0.0, p.velocity.z)
	if h.length() < 1.5:
		return
	var behind: float = atan2(-h.x, -h.z) + PI
	yaw = CameraMath.step_yaw(yaw, behind, cfg.camera_auto_align_rate * delta)

## Movement basis from camera yaw: returns world-space wish direction.
func wish_direction(move_input: Vector2) -> Vector3:
	var basis_yaw: Basis = Basis(Vector3.UP, yaw)
	var local: Vector3 = Vector3(move_input.x, 0.0, move_input.y)
	var world: Vector3 = basis_yaw * local
	world.y = 0.0
	return world.normalized() if world.length() > 0.001 else Vector3.ZERO
