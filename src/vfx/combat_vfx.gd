class_name CombatVfx
extends Node3D
## Signal-driven combat VFX (Phase 5): slash arcs, hit sparks, armor
## rings. Subscribes to the player's feedback signals on ready; spawns
## short-lived nodes and frees them in _process. Never mutates gameplay.

var cfg: TuningConfig
var _player = null
var _fx: Array = []
var _last_tier: int = -1
var _spark_mesh: BoxMesh

func _ready() -> void:
	cfg = load("res://config/tuning.tres")
	_spark_mesh = BoxMesh.new()
	_spark_mesh.size = Vector3(0.07, 0.07, 0.07)
	var ps: Array = get_tree().get_nodes_in_group("player")
	if ps.size() == 0:
		return
	_player = ps[0]
	_last_tier = _player.armor.tier
	_player.swing_performed.connect(_on_swing)
	_player.hit_landed.connect(func(pos: Vector3, _h: bool, _p: bool) -> void: _spawn_sparks(pos))
	_player.plunge_bounced.connect(func(pos: Vector3) -> void: _spawn_sparks(pos))
	_player.armor_changed.connect(_on_armor_changed)

func _mat(color: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_color = color
	return m

func _on_swing(step: int, grim: bool) -> void:
	if _player == null:
		return
	var color := Color(0.92, 0.95, 1.0, 0.9)
	if grim:
		color = Color(0.3, 0.08, 0.45, 0.9)
	elif step == 2 and _player.armor.tier == ArmorState.Tier.GOLD:
		color = Color(1.0, 0.8, 0.25, 0.95)
	var pivot: Node3D = _player.body_pivot
	var facing: Vector3 = -pivot.global_transform.basis.z
	facing.y = 0.0
	facing = facing.normalized()
	var mi := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(1.5, 0.32, 0.04)
	mi.mesh = box
	mi.material_override = _mat(color)
	add_child(mi)
	mi.global_position = pivot.global_position + Vector3(0, 1.25, 0) + facing * 1.15
	mi.look_at(mi.global_position + facing, Vector3.UP)
	mi.rotate_object_local(Vector3.FORWARD, -0.7)
	_fx.append({"node": mi, "vel": Vector3.ZERO, "life": 0.12, "max": 0.12, "kind": "slash", "alpha": color.a})

func _spawn_sparks(pos: Vector3) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = randi()
	for i in 6:
		var mi := MeshInstance3D.new()
		mi.mesh = _spark_mesh
		mi.material_override = _mat(Color(0.93, 0.91, 0.84, 1.0))
		add_child(mi)
		mi.global_position = pos + Vector3(0, 0.6, 0)
		var vel := Vector3(rng.randf_range(-2.2, 2.2), rng.randf_range(1.5, 4.2), rng.randf_range(-2.2, 2.2))
		_fx.append({"node": mi, "vel": vel, "life": 0.25, "max": 0.25, "kind": "spark", "alpha": 1.0})

func _on_armor_changed(tier: int, _hp: int) -> void:
	if _player == null or _last_tier < 0:
		_last_tier = tier
		return
	if tier != _last_tier:
		var ring := GoldShockwaveRing.new()
		ring.color = Color(1.0, 0.32, 0.25) if tier < _last_tier else Color(1.0, 0.8, 0.25)
		ring.radius_max = 1.6
		ring.duration = 0.3
		add_child(ring)
		ring.global_position = _player.global_position + Vector3(0, 0.25, 0)
	_last_tier = tier

func _process(delta: float) -> void:
	for i in range(_fx.size() - 1, -1, -1):
		var fx: Dictionary = _fx[i]
		fx["life"] = float(fx["life"]) - delta
		var node: Node3D = fx["node"]
		if float(fx["life"]) <= 0.0:
			node.queue_free()
			_fx.remove_at(i)
			continue
		if fx["kind"] == "slash":
			node.rotate_y(11.0 * delta)
		else:
			var vel: Vector3 = fx["vel"]
			vel.y -= 16.0 * delta
			fx["vel"] = vel
			node.global_position += vel * delta
		var m: StandardMaterial3D = node.material_override
		if m:
			m.albedo_color.a = float(fx["alpha"]) * clampf(float(fx["life"]) / float(fx["max"]), 0.0, 1.0)
