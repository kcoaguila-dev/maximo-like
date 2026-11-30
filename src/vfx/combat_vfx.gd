class_name CombatVfx
extends Node3D
## Signal-driven combat VFX (Phase 5): slash arcs, hit sparks, armor
## rings. Subscribes to the player's feedback signals on ready; spawns
## short-lived nodes and frees them in _process. Never mutates gameplay.

const BONE_SCENES: Array = [
	preload("res://assets/packs/halloween/gltf/skull.gltf"),
	preload("res://assets/packs/halloween/gltf/bone_A.gltf"),
	preload("res://assets/packs/halloween/gltf/bone_B.gltf"),
]

var cfg: TuningConfig
var _player = null
var _fx: Array = []
var _debris: Array = []
var _last_tier: int = -1
var _spark_mesh: BoxMesh
var _bone_mesh: BoxMesh
var _reticle: MeshInstance3D
var _arc_mesh: ArrayMesh = null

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
	_player.died.connect(func() -> void: _spawn_ember_burst(_player.global_position))
	_player.respawned.connect(_on_player_respawned)
	_player.storm_arc.connect(_spawn_lightning)
	for e in get_tree().get_nodes_in_group("enemies"):
		e.died.connect(_on_enemy_died)
		if e.has_signal("hit_blocked"):
			e.hit_blocked.connect(func(pos: Vector3, _b: bool) -> void: spawn_clang(pos))
		if e.has_signal("struck"):
			e.struck.connect(_on_enemy_struck.bind(e))
	for b in get_tree().get_nodes_in_group("breakable"):
		if b.has_signal("shattered"):
			b.shattered.connect(_on_grave_shattered.bind(b))
		# BuriedChests burst their own LootFountain on plunge now —
		# no secret_found loot hook here (it would double the fountain).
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

## Curved slash-arc band (built once): a crescent strip in the XY
## plane, inner r 0.8 / outer r 1.3, spanning +-75 degrees — the
## exact half-angle of the melee hit cones it visualises.
func _get_arc_mesh() -> ArrayMesh:
	if _arc_mesh != null:
		return _arc_mesh
	var verts := PackedVector3Array()
	var idx := PackedInt32Array()
	var segs: int = 10
	for i in segs + 1:
		var a: float = lerpf(-1.309, 1.309, float(i) / segs)
		verts.append(Vector3(cos(a) * 0.8, sin(a) * 0.8, 0))
		verts.append(Vector3(cos(a) * 1.3, sin(a) * 1.3, 0))
	for i in segs:
		var b: int = i * 2
		idx.append_array([b, b + 1, b + 2, b + 1, b + 3, b + 2])
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_INDEX] = idx
	_arc_mesh = ArrayMesh.new()
	_arc_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return _arc_mesh

func _on_swing(step: int) -> void:
	if _player == null:
		return
	# Gold armor tints every swing warm gold; the heavy finisher
	# burns orange in any tier; light swings stay pale steel.
	var color := Color(0.92, 0.95, 1.0, 0.9)
	if _player.armor.tier == ArmorState.Tier.GOLD:
		color = Color(1.0, 0.8, 0.25, 0.95)
	elif _player.relics != null and _player.relics.has(RelicState.FLAMEBLADE):
		color = Color(1.0, 0.58, 0.18, 0.95)  # ignited blade arc
	elif step == 2:
		color = Color(1.0, 0.62, 0.3, 0.95)
	var pivot: Node3D = _player.body_pivot
	var facing: Vector3 = -pivot.global_transform.basis.z
	facing.y = 0.0
	facing = facing.normalized()
	var mi := MeshInstance3D.new()
	mi.mesh = _get_arc_mesh()
	var m := _mat(color)
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	mi.material_override = m
	add_child(mi)
	mi.global_position = pivot.global_position + Vector3(0, 1.25, 0) + facing * 1.0
	mi.look_at(mi.global_position + facing, Vector3.UP)
	match step:
		0:
			mi.rotate_object_local(Vector3.RIGHT, PI * 0.42)  # horizontal sweep
		1:
			mi.rotate_object_local(Vector3.FORWARD, -0.65)  # diagonal cross-cut
		_:
			mi.rotate_object_local(Vector3.FORWARD, 0.12)  # overhead cleave
	_fx.append({"node": mi, "vel": Vector3.ZERO, "life": 0.14, "max": 0.14, "kind": "slash", "alpha": color.a})

## Metallic CLANG sparks: a tight burst of pale steel chips when a
## hit is deflected (Boneguard shield, Warden guard, crow hover).
func spawn_clang(pos: Vector3) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = randi()
	for i in 8:
		var mi := MeshInstance3D.new()
		mi.mesh = _spark_mesh
		mi.material_override = _mat(Color(0.78, 0.86, 1.0, 1.0))
		add_child(mi)
		mi.global_position = pos
		var vel := Vector3(rng.randf_range(-3.4, 3.4), rng.randf_range(0.8, 3.6), rng.randf_range(-3.4, 3.4))
		_fx.append({"node": mi, "vel": vel, "life": 0.2, "max": 0.2, "kind": "spark", "alpha": 1.0})

func _spawn_sparks(pos: Vector3) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = randi()
	# Flameblade hits throw fiery sparks instead of pale steel.
	var fiery: bool = _player != null and _player.relics != null \
		and _player.relics.has(RelicState.FLAMEBLADE)
	var col := Color(1.0, 0.55, 0.15, 1.0) if fiery else Color(0.93, 0.91, 0.84, 1.0)
	for i in (9 if fiery else 6):
		var mi := MeshInstance3D.new()
		mi.mesh = _spark_mesh
		mi.material_override = _mat(col)
		add_child(mi)
		mi.global_position = pos + Vector3(0, 0.6, 0)
		var vel := Vector3(rng.randf_range(-2.2, 2.2), rng.randf_range(1.5, 4.2), rng.randf_range(-2.2, 2.2))
		_fx.append({"node": mi, "vel": vel, "life": 0.25, "max": 0.25, "kind": "spark", "alpha": 1.0})

## Crimson enemy slash arc: the visible reach of a melee strike,
## sized to the enemy's attack_range — the mirror of the player's
## own arc. Whiffs show it too; readability is the point.
func _on_enemy_struck(radius: float, is_spin: bool, e) -> void:
	if not is_instance_valid(e):
		return
	if is_spin:
		var ring := GoldShockwaveRing.new()
		ring.color = Color(0.88, 0.16, 0.12)
		ring.radius_max = radius
		ring.duration = 0.3
		add_child(ring)
		ring.global_position = e.global_position + Vector3(0, 0.3, 0)
		return
	var facing: Vector3 = -e.global_transform.basis.z
	facing.y = 0.0
	if facing.length() < 0.01:
		return
	facing = facing.normalized()
	var mi := MeshInstance3D.new()
	mi.mesh = _get_arc_mesh()
	var m := _mat(Color(0.88, 0.16, 0.12, 0.85))
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	mi.material_override = m
	add_child(mi)
	# Honest telegraphy: the band is centred on the enemy and its
	# outer edge IS the hit radius the base class checks
	# (attack_range + 0.2, +-75 degrees) — the drawing and the
	# hit test are the same shape, no forward offset, no padding.
	var s: float = radius / 1.3
	mi.scale = Vector3.ONE * s
	mi.global_position = e.global_position + Vector3(0, 1.1, 0)
	mi.look_at(mi.global_position + facing, Vector3.UP)
	mi.rotate_object_local(Vector3.RIGHT, PI * 0.42)
	_fx.append({"node": mi, "vel": Vector3.ZERO, "life": 0.18, "max": 0.18, "kind": "slash", "alpha": 0.85})

## Storm Boomerang chain: a jagged cyan bolt of spark segments.
func _spawn_lightning(from_pos: Vector3, to_pos: Vector3) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = randi()
	var pts: Array = [from_pos]
	var segs: int = 5
	for i in range(1, segs):
		var t: float = float(i) / segs
		var p: Vector3 = from_pos.lerp(to_pos, t)
		p += Vector3(rng.randf_range(-0.22, 0.22), rng.randf_range(-0.22, 0.22), rng.randf_range(-0.22, 0.22))
		pts.append(p)
	pts.append(to_pos)
	for i in pts.size() - 1:
		var a: Vector3 = pts[i]
		var b: Vector3 = pts[i + 1]
		var mi := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(0.055, 0.055, a.distance_to(b))
		mi.mesh = bm
		mi.material_override = _mat(Color(0.55, 0.95, 1.0, 1.0))
		add_child(mi)
		mi.global_position = (a + b) * 0.5
		mi.look_at(b, Vector3.UP)
		_fx.append({"node": mi, "vel": Vector3.ZERO, "life": 0.16, "max": 0.16, "kind": "static", "alpha": 1.0})

## Shattering Ember Core burst on the player's death.
func _spawn_ember_burst(pos: Vector3) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = randi()
	for i in 14:
		var mi := MeshInstance3D.new()
		mi.mesh = _bone_mesh
		mi.material_override = _mat(Color(1.0, 0.5, 0.14, 1.0))
		add_child(mi)
		mi.global_position = pos + Vector3(0, 1.0, 0)
		var vel := Vector3(rng.randf_range(-3.6, 3.6), rng.randf_range(2.0, 5.2), rng.randf_range(-3.6, 3.6))
		_fx.append({"node": mi, "vel": vel, "life": 0.7, "max": 0.7, "kind": "spark", "alpha": 1.0})

## Golden shrine shimmer when the respawn completes.
func _on_player_respawned() -> void:
	if _player == null:
		return
	var ring := GoldShockwaveRing.new()
	ring.color = Color(0.95, 0.85, 0.45)
	ring.radius_max = 1.6
	ring.duration = 0.45
	add_child(ring)
	ring.global_position = _player.global_position + Vector3(0, 0.25, 0)

func _on_enemy_died(e) -> void:
	if e is CryptSkeleton:
		_spawn_bone_debris(e.global_position)
	else:
		_spawn_bone_burst(e.global_position)
	_spawn_loot(e.global_position, e.global_position.y, 3, 2)

func _on_grave_shattered(b) -> void:
	_spawn_loot(b.global_position, b.global_position.y, 2, 1)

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
## Guarded: stage_01's lockdown path and ambush_grave can both
## offer the same enemy - a double hook would double the loot.
func hook_enemy(e) -> void:
	if e.has_signal("died") and not e.died.is_connected(_on_enemy_died):
		e.died.connect(_on_enemy_died)
	if e.has_signal("hit_blocked") and not e.hit_blocked.is_connected(_on_enemy_hit_blocked):
		e.hit_blocked.connect(_on_enemy_hit_blocked)
	if e.has_signal("struck") and not e.struck.is_connected(_on_enemy_struck.bind(e)):
		e.struck.connect(_on_enemy_struck.bind(e))

func _on_enemy_hit_blocked(pos: Vector3, _b: bool) -> void:
	spawn_clang(pos)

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

## Physical bone burst (CryptSkeleton popcorn death): real KayKit
## bone/skull pieces tumble out with gravity, bounce 1-2 times on
## the ground the skeleton died on, then fade and free at 2.2 s.
## Simulated here in _process — VFX-only, never gameplay.
func _spawn_bone_debris(pos: Vector3) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = randi()
	var picks: Array = [0, 1, 2, 1, 2, 1]  # skull + bones mix
	for pick in picks:
		var piece: Node3D = BONE_SCENES[pick].instantiate()
		add_child(piece)
		piece.global_position = pos + Vector3(rng.randf_range(-0.25, 0.25), 0.9, rng.randf_range(-0.25, 0.25))
		piece.scale = Vector3.ONE * rng.randf_range(0.55, 0.85)
		piece.rotation = Vector3(rng.randf() * TAU, rng.randf() * TAU, rng.randf() * TAU)
		var mats: Array = []
		for mi in piece.find_children("", "MeshInstance3D", true, false):
			var src: Material = mi.get_active_material(0)
			if src is StandardMaterial3D:
				var dup: StandardMaterial3D = src.duplicate()
				dup.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
				mi.material_override = dup
				mats.append(dup)
		_debris.append({
			"node": piece, "mats": mats,
			"vel": Vector3(rng.randf_range(-2.8, 2.8), rng.randf_range(3.2, 5.6), rng.randf_range(-2.8, 2.8)),
			"axis": Vector3(rng.randf_range(-1, 1), rng.randf_range(-1, 1), rng.randf_range(-1, 1)).normalized(),
			"spin": rng.randf_range(4.0, 9.0),
			"floor_y": pos.y, "life": 2.2})

func _update_debris(delta: float) -> void:
	for i in range(_debris.size() - 1, -1, -1):
		var d: Dictionary = _debris[i]
		d["life"] = float(d["life"]) - delta
		var node: Node3D = d["node"]
		if float(d["life"]) <= 0.0:
			node.queue_free()
			_debris.remove_at(i)
			continue
		var vel: Vector3 = d["vel"]
		vel.y -= 16.0 * delta
		node.global_position += vel * delta
		var rest_y: float = float(d["floor_y"]) + 0.12
		if node.global_position.y < rest_y and vel.y < 0.0:
			node.global_position.y = rest_y
			vel.y = -vel.y * 0.42 if vel.y < -1.2 else 0.0
			vel.x *= 0.7
			vel.z *= 0.7
			d["spin"] = float(d["spin"]) * 0.55
		d["vel"] = vel
		if vel.length() > 0.05:
			node.rotate(d["axis"], float(d["spin"]) * delta)
		if float(d["life"]) < 0.4:
			var a: float = clampf(float(d["life"]) / 0.4, 0.0, 1.0)
			for m in d["mats"]:
				m.albedo_color.a = a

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
	_update_debris(delta)
	for i in range(_fx.size() - 1, -1, -1):
		var fx: Dictionary = _fx[i]
		fx["life"] = float(fx["life"]) - delta
		var node: Node3D = fx["node"]
		if float(fx["life"]) <= 0.0:
			node.queue_free()
			_fx.remove_at(i)
			continue
		if fx["kind"] == "slash":
			node.scale = node.scale * (1.0 + 1.4 * delta)  # arc blooms, then fades
		elif fx["kind"] == "static":
			pass  # lightning segments hang in place and fade
		else:
			var vel: Vector3 = fx["vel"]
			vel.y -= 16.0 * delta
			fx["vel"] = vel
			node.global_position += vel * delta
		var m: StandardMaterial3D = node.material_override
		if m:
			m.albedo_color.a = float(fx["alpha"]) * clampf(float(fx["life"]) / float(fx["max"]), 0.0, 1.0)
