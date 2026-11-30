class_name RollingBell
extends Area3D
## A bronze bell that periodically rolls the catacomb lane from the
## Zone 4 door to the south exit: jump it, or let it bowl the room.

@export var lane_x: float = 28.0
@export var z_start: float = -40.0
@export var z_end: float = -88.0
@export var speed: float = 5.0
@export var pause_seconds: float = 3.0

var _rolling: bool = false
var _wait: float = 2.0
var _hit_done: Array = []
@onready var bell_mesh: MeshInstance3D = $Bell

func _ready() -> void:
	visible = false
	monitoring = false

func _physics_process(delta: float) -> void:
	if not _rolling:
		_wait -= delta
		if _wait <= 0.0:
			_start_roll()
		return
	position.z -= speed * delta
	position.y = _lane_y(position.z)
	bell_mesh.rotation.x -= speed * delta / 0.55
	_check_hits()
	if position.z <= z_end:
		_rolling = false
		visible = false
		monitoring = false
		_wait = pause_seconds

func _start_roll() -> void:
	_rolling = true
	_hit_done.clear()
	position = Vector3(lane_x, _lane_y(z_start), z_start)
	visible = true
	monitoring = true
	get_tree().call_group("audio_manager", "play", "bell_chime")

func _lane_y(z: float) -> float:
	# Zone 4 / landing height (floor 5.0 + bell radius), then the rise
	# over the mouth corridor into the hall (floor 6.0). Heights track
	# the v2 terrain rebuild (Z4 4.5->5.0, catacombs 3.7->6.0).
	if z > -59.5:
		return 5.6
	if z > -62.0:
		return 5.6 + 1.05 * ((-z - 59.5) / 2.5)
	return 6.65

func _check_hits() -> void:
	for body in get_overlapping_bodies():
		if body in _hit_done:
			continue
		if body.is_in_group("player"):
			_hit_done.append(body)
			body.take_damage(1, global_position)
		elif body.is_in_group("enemies") and not body.has_signal("boss_died"):
			_hit_done.append(body)
			if body.take_hit(40, global_position, {"heavy": true}):
				var ps: Array = get_tree().get_nodes_in_group("player")
				if ps.size() > 0:
					PlayerCombat.reward_kill(ps[0], body)
