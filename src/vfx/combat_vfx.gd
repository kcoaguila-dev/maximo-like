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
var _bone_mesh: BoxMesh
var _reticle: MeshInstance3D

func _ready() -> void:
	add_to_group("combat_vfx")
	cfg = load("res://config/tuning.tres")
	_spark_mesh = BoxMesh.new()
	_spark_mesh.size = Vector3(0.07, 0.07, 0.07)
	_bone_mesh = BoxMesh.new()
	_bone_mesh.size = Vector3(0.16, 0.16, 0.16)
	var ps: Array = get_tree().get_nodes_in_group("player")
	if ps.size() == 0:
		return
	_player = ps[0]
	_last_tier = _player.armor.tier
	_player.swing_performed.connect(_on_swing)
	_player.hit_landed.connect(func(pos: Vector3, _h: bool, _p: bool) -> void: _spawn_sparks(pos))
	_player.parry_landed.connect(func(pos: Vector3) -> void: _spawn_parry_burst(pos))
	_player.spin_slash_performed.connect(_on_spin_slash)
	_player.plunge_bounced.connect(func(pos: Vector3) -> void: _spawn_sparks(pos))
	_player.armor_changed.connect(_on_armor_changed)
	for e in get_tree().get_nodes_in_group("enemies"):
		e.died.connect(_on_enemy_died)
	for b in get_tree().get_nodes_in_group("breakable"):
		if b.has_signal("shattered"):
			b.shattered.connect(_on_grave_shattered.bind(b))
		if b.has_signal("secret_found"):
			b.secret_found.connect(_on_chest_opened.bind(b))
	_reticle = MeshInstance3D.new()
	var tor := TorusMesh.new()
	tor.inner_radius = 0.42
	tor.outer_radius = 0.52
	tor.rings = 24
	_reticle.mesh = tor
	_reticle.material_override = _mat(Color(1.0, 0.35, 0.3, 0.9))
	_reticle.visible = false
	add_child(_reticle)

func _mat(color: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_color = color
	return m

func _on_swing(step: int) -> void:
	if _player == null:
		return
	var color := Color(0.92, 0.95, 1.0, 0.9)
	if step == 2 and _player.armor.tier == ArmorState.Tier.GOLD:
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

func _on_enemy_died(e) -> void:
	_spawn_bone_burst(e.global_position)
	_spawn_loot(e.global_position, e.global_position.y, 3, 2)

func _on_grave_shattered(b) -> void:
	_spawn_loot(b.global_position, b.global_position.y, 2, 1)

func _on_chest_opened(b) -> void:
	_spawn_loot(b.global_position, b.global_position.y, 4, 2)

func _spawn_loot(pos: Vector3, ground_y: float, n_gold: int, n_spirit: int) -> void:
	if _player == null:
		return
	for i in n_gold:
		var orb := LootOrb.new()
		add_child(orb)
		orb.setup("gold", pos, ground_y, _player)
	for i in n_spirit:
		var orb2 := LootOrb.new()
		add_child(orb2)
		orb2.setup("spirit", pos, ground_y, _player)

## Late-spawned enemies (Ambush Graves) hook their death fountain here.
func hook_enemy(e) -> void:
	if e.has_signal("died"):
		e.died.connect(_on_enemy_died)

func _spawn_parry_burst(pos: Vector3) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = randi()
	for i in 10:
		var mi := MeshInstance3D.new()
		mi.mesh = _bone_mesh
		mi.material_override = _mat(Color(1.0, 0.84, 0.3, 1.0))
		add_child(mi)
		mi.global_position = pos + Vector3(0, 1.1, 0)
		var vel := Vector3(rng.randf_range(-3.2, 3.2), rng.randf_range(1.5, 4.2), rng.randf_range(-3.2, 3.2))
		_fx.append({"node": mi, "vel": vel, "life": 0.4, "max": 0.4, "kind": "spark", "alpha": 1.0})

## Diegetic low-HP tell for the gatekeeper: periodic violet sparks
## while it is below half health (no boss bar in Stage 1).
func spawn_wound_sparks(pos: Vector3) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = randi()
	for i in 3:
		var mi := MeshInstance3D.new()
		mi.mesh = _bone_mesh
		mi.material_override = _mat(Color(0.62, 0.3, 0.95, 1.0))
		add_child(mi)
		mi.global_position = pos + Vector3(rng.randf_range(-0.6, 0.6), rng.randf_range(0.6, 1.8), rng.randf_range(-0.6, 0.6))
		var vel := Vector3(rng.randf_range(-1.2, 1.2), rng.randf_range(0.8, 2.2), rng.randf_range(-1.2, 1.2))
		_fx.append({"node": mi, "vel": vel, "life": 0.45, "max": 0.45, "kind": "spark", "alpha": 1.0})

func _spawn_bone_burst(pos: Vector3) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = randi()
	for i in 6:
		var mi := MeshInstance3D.new()
		mi.mesh = _bone_mesh
		mi.material_override = _mat(Color(0.93, 0.91, 0.84, 1.0))
		add_child(mi)
		mi.global_position = pos + Vector3(0, 0.8, 0)
		var vel := Vector3(rng.randf_range(-2.6, 2.6), rng.randf_range(2.0, 4.6), rng.randf_range(-2.6, 2.6))
		_fx.append({"node": mi, "vel": vel, "life": 0.5, "max": 0.5, "kind": "spark", "alpha": 1.0})

func _on_spin_slash(pos: Vector3) -> void:
	var ring := GoldShockwaveRing.new()
	ring.color = Color(0.78, 0.95, 1.0)
	ring.radius_max = _player.cfg.spin_slash_radius if _player else 2.6
	ring.duration = 0.25
	add_child(ring)
	ring.global_position = pos + Vector3(0, 0.4, 0)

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
	if _reticle:
		var tgt = null
		if _player and _player.rig:
			tgt = _player.rig.lock_target
		if tgt and is_instance_valid(tgt) and tgt.get("dead") != true:
			_reticle.visible = true
			_reticle.global_position = tgt.global_position + Vector3(0, 2.25, 0)
			_reticle.rotate_y(2.4 * delta)
		else:
			_reticle.visible = false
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
