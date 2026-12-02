class_name RollingBell
extends Area3D
## A bronze bell that periodically rolls a lane from its top
## to its bottom: jump it, sidestep it, or let it bowl the
## lane's other occupants. In v2 it patrols the Zone 6
## causeway, bowling down from S2's end to the crypt door.

@export var from_pos: Vector3 = Vector3(54.24, 9.3, -60.95)
@export var to_pos: Vector3 = Vector3(49.2, 6.55, -56.2)
@export var speed: float = 5.0
@export var pause_seconds: float = 3.0

var _rolling: bool = false
var _wait: float = 2.0
var _t: float = 0.0
var _spin: float = 0.0
var _hit_done: Array = []
var _chime: AudioStreamPlayer3D
@onready var bell_mesh: MeshInstance3D = $Bell

func _ready() -> void:
	visible = false
	monitoring = false
	position = from_pos
	# The warning chime is POSITIONAL: the AudioManager pool is global,
	# so routing this through it pinged the whole map every cycle.
	_chime = AudioStreamPlayer3D.new()
	_chime.name = "Chime"
	_chime.stream = _chime_stream()
	_chime.max_distance = 30.0
	add_child(_chime)

func _chime_stream() -> AudioStream:
	for ext in ["wav", "ogg"]:
		var path: String = "res://assets/audio/bell_chime.%s" % ext
		if ResourceLoader.exists(path):
			return load(path)
	return SfxSynth.build("bell_chime")

func _physics_process(delta: float) -> void:
	if not _rolling:
		_wait -= delta
		if _wait <= 0.0:
			_start_roll()
		return
	var lane: Vector3 = to_pos - from_pos
	var len: float = maxf(lane.length(), 0.01)
	_t += speed * delta / len
	position = from_pos + lane * minf(_t, 1.0)
	# Spin around the horizontal axis perpendicular to travel,
	# signed so the top of the bell moves with the lane. The
	# basis is set from a cumulative angle: rotate() would
	# precess, since the axis is in world space.
	var dir: Vector3 = lane / len
	var axis: Vector3 = Vector3(dir.z, 0, -dir.x)
	if axis.length() > 0.01:
		_spin += speed * delta / 0.55
		bell_mesh.basis = Basis(axis.normalized(), _spin)
	_check_hits()
	if _t >= 1.0:
		_rolling = false
		visible = false
		monitoring = false
		_wait = pause_seconds

func _start_roll() -> void:
	_rolling = true
	_hit_done.clear()
	_t = 0.0
	position = from_pos
	visible = true
	monitoring = true
	_chime.play()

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
