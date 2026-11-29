class_name CameraRig
extends Node3D
## Orbit camera: yaw/pitch on this rig, SpringArm handles wall collision,
## soft lock-on steers yaw toward the target (CameraMath, pure).

var cfg: TuningConfig
var yaw: float = 0.0
var pitch: float = -0.30
var lock_target: Node3D = null

@onready var spring: SpringArm3D = $SpringArm3D

func _ready() -> void:
	cfg = load("res://config/tuning.tres")
	spring.spring_length = cfg.camera_distance

func rotate_by(dx: float, dy: float) -> void:
	yaw -= dx * cfg.camera_sensitivity * 200.0 * 0.01
	pitch = CameraMath.clamp_pitch(pitch + dy * cfg.camera_sensitivity * 200.0 * 0.01, cfg)

func apply_joy_look(look: Vector2, delta: float) -> void:
	yaw -= look.x * 2.4 * delta
	pitch = CameraMath.clamp_pitch(pitch + look.y * 2.4 * delta, cfg)

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		yaw -= event.relative.x * cfg.camera_sensitivity
		pitch = CameraMath.clamp_pitch(pitch + event.relative.y * cfg.camera_sensitivity, cfg)

func _process(delta: float) -> void:
	if lock_target and is_instance_valid(lock_target):
		var desired: float = CameraMath.yaw_toward_point(global_position, lock_target.global_position)
		yaw = CameraMath.step_yaw(yaw, desired, cfg.lockon_turn_rate * delta)
	rotation = Vector3(pitch, yaw, 0.0)

## Movement basis from camera yaw: returns world-space wish direction.
func wish_direction(move_input: Vector2) -> Vector3:
	var basis_yaw: Basis = Basis(Vector3.UP, yaw)
	var local: Vector3 = Vector3(move_input.x, 0.0, move_input.y)
	var world: Vector3 = basis_yaw * local
	world.y = 0.0
	return world.normalized() if world.length() > 0.001 else Vector3.ZERO
