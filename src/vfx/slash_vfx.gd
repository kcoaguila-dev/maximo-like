class_name SlashVfx
extends RefCounted
## Slash / spark component of CombatVfx (Phase E split): the
## pooled slash-arc shader materials, the pooled spark-streak
## pool, all transient burst effects (sparks, clang, parry,
## lightning, dust, ember and bone bursts, wound sparks) and
## the per-frame transient-fx tick. Owned by the CombatVfx
## facade; every spawned node is added to the HOST so the
## facade's child counts (and the suites' leak checks) keep
## their meaning.

var host = null  # CombatVfx (untyped: avoids a cyclic class ref)
var _fx: Array = []
var _arc_mesh: ArrayMesh = null
var _arc_mats: Array = []
var _arc_next: int = 0
var _bone_mesh: BoxMesh

func setup() -> void:
	_bone_mesh = BoxMesh.new()
	_bone_mesh.size = Vector3(0.16, 0.16, 0.16)
	_build_arc_pool()
	_build_spark_pool()

func _build_arc_pool() -> void:
	var arc_shader: Shader = load("res://assets/slash_arc.gdshader")
	for i in host.cfg.vfx_arc_pool_size:
		var sm := ShaderMaterial.new()
		sm.shader = arc_shader
		_arc_mats.append(sm)

func _next_arc_mat(color: Color) -> ShaderMaterial:
	var m: ShaderMaterial = _arc_mats[_arc_next]
	_arc_next = (_arc_next + 1) % _arc_mats.size()
	m.set_shader_parameter("arc_color", color)
	m.set_shader_parameter("fade", 1.0)
	return m

func _build_spark_pool() -> void:
	host._spark_pool = Node3D.new()
	host._spark_pool.name = "SparkPool"
	host.add_child(host._spark_pool)
	var quad := QuadMesh.new()
	quad.size = Vector2(0.055, 0.36)
	var tex: Texture2D = load("res://assets/textures/flame_soft.png")
	for i in host.cfg.vfx_spark_pool_size:
		var mi := MeshInstance3D.new()
		mi.mesh = quad
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		m.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.albedo_texture = tex
		m.albedo_color = Color(1, 1, 1, 1)
		mi.material_override = m
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.visible = false
		host._spark_pool.add_child(mi)

func _take_streak(color: Color) -> MeshInstance3D:
	if host._spark_pool == null or host._spark_pool.get_child_count() == 0:
		return null
	var mi: MeshInstance3D = host._spark_pool.get_child(0)
	host._spark_pool.remove_child(mi)
	host.add_child(mi)
	(mi.material_override as StandardMaterial3D).albedo_color = color
	mi.visible = true
	return mi

func _release_streak(mi: MeshInstance3D) -> void:
	host.remove_child(mi)
	mi.visible = false
	host._spark_pool.add_child(mi)

func _orient_streak(mi: MeshInstance3D, vel: Vector3) -> void:
	if vel.length() < 0.2:
		return
	var y: Vector3 = vel.normalized()
	var to_cam: Vector3 = Vector3.UP
	var cam: Camera3D = host.get_viewport().get_camera_3d() if host.get_viewport() else null
	if cam != null:
		to_cam = cam.global_position - mi.global_position
	var x: Vector3 = y.cross(to_cam)
	if x.length() < 0.05:
		return
	x = x.normalized()
	var z: Vector3 = x.cross(y).normalized()
	var stretch: float = clampf(vel.length() / 5.0, 0.6, 1.7)
	mi.global_transform.basis = Basis(x, y * stretch, z)

func _mat(color: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_color = color
	return m

func get_arc_mesh() -> ArrayMesh:
	if _arc_mesh != null:
		return _arc_mesh
	var verts := PackedVector3Array()
	var uvs := PackedVector2Array()
	var idx := PackedInt32Array()
	var segs: int = 10
	for i in segs + 1:
		var a: float = lerpf(-1.309, 1.309, float(i) / segs)
		verts.append(Vector3(cos(a) * 0.8, sin(a) * 0.8, 0))
		verts.append(Vector3(cos(a) * 1.3, sin(a) * 1.3, 0))
		# UV.x sweeps the arc (0 tail -> 1 leading edge), UV.y
		# crosses it (0 inner -> 1 outer): the slash shader's
		# hot edge and swept dissolve read exactly these.
		uvs.append(Vector2(float(i) / segs, 0.0))
		uvs.append(Vector2(float(i) / segs, 1.0))
	for i in segs:
		var b: int = i * 2
		idx.append_array([b, b + 1, b + 2, b + 1, b + 3, b + 2])
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = idx
	_arc_mesh = ArrayMesh.new()
	_arc_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return _arc_mesh

func on_swing(step: int) -> void:
	if host._player == null:
		return
	# Gold armor tints every swing warm gold; the heavy finisher
	# burns orange in any tier; light swings stay pale steel.
	var color := Color(0.92, 0.95, 1.0, 0.9)
	if host._player.armor.tier == ArmorState.Tier.GOLD:
		color = Color(1.0, 0.8, 0.25, 0.95)
	elif host._player.relics != null and host._player.relics.has(RelicState.FLAMEBLADE):
		color = Color(1.0, 0.58, 0.18, 0.95)  # ignited blade arc
	elif step == 2:
		color = Color(1.0, 0.62, 0.3, 0.95)
	var pivot: Node3D = host._player.body_pivot
	var facing: Vector3 = -pivot.global_transform.basis.z
	facing.y = 0.0
	facing = facing.normalized()
	var mi := MeshInstance3D.new()
	mi.mesh = get_arc_mesh()
	var sm := _next_arc_mat(color)
	mi.material_override = sm
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	host.add_child(mi)
	mi.global_position = pivot.global_position + Vector3(0, 1.25, 0) + facing * 1.0
	mi.look_at(mi.global_position + facing, Vector3.UP)
	match step:
		0:
			mi.rotate_object_local(Vector3.RIGHT, PI * 0.42)  # horizontal sweep
		1:
			mi.rotate_object_local(Vector3.FORWARD, -0.65)  # diagonal cross-cut
		_:
			mi.rotate_object_local(Vector3.FORWARD, 0.12)  # overhead cleave
	_fx.append({"node": mi, "vel": Vector3.ZERO, "life": 0.14, "max": 0.14, "kind": "slash", "alpha": color.a, "mat": sm})

func _burst_streaks(pos: Vector3, color: Color, count: int, spread: float, up_min: float, up_max: float, life: float) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = randi()
	for i in count:
		var mi := _take_streak(color)
		if mi == null:
			return
		mi.global_position = pos
		var vel := Vector3(rng.randf_range(-spread, spread), rng.randf_range(up_min, up_max), rng.randf_range(-spread, spread))
		_orient_streak(mi, vel)
		_fx.append({"node": mi, "vel": vel, "life": life, "max": life, "kind": "streak", "alpha": color.a, "mat": mi.material_override, "pooled": true})

func spawn_clang(pos: Vector3) -> void:
	_burst_streaks(pos, Color(0.78, 0.86, 1.0, 1.0), 8, 3.4, 0.8, 3.6, 0.2)

func spawn_sparks(pos: Vector3) -> void:
	# Flameblade hits throw fiery sparks instead of pale steel.
	var fiery: bool = host._player != null and host._player.relics != null \
		and host._player.relics.has(RelicState.FLAMEBLADE)
	var col := Color(1.0, 0.55, 0.15, 1.0) if fiery else Color(0.93, 0.91, 0.84, 1.0)
	_burst_streaks(pos + Vector3(0, 0.6, 0), col, 9 if fiery else 6, 2.2, 1.5, 4.2, 0.25)

func on_enemy_struck(radius: float, is_spin: bool, e) -> void:
	if not is_instance_valid(e):
		return
	if is_spin:
		var ring := GoldShockwaveRing.new()
		ring.color = Color(0.88, 0.16, 0.12)
		ring.radius_max = radius
		ring.duration = 0.3
		host.add_child(ring)
		ring.global_position = e.global_position + Vector3(0, 0.3, 0)
		return
	var facing: Vector3 = -e.global_transform.basis.z
	facing.y = 0.0
	if facing.length() < 0.01:
		return
	facing = facing.normalized()
	var mi := MeshInstance3D.new()
	mi.mesh = get_arc_mesh()
	var sm := _next_arc_mat(Color(0.88, 0.16, 0.12, 0.85))
	mi.material_override = sm
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	host.add_child(mi)
	# Honest telegraphy: the band is centred on the enemy and its
	# outer edge IS the hit radius the base class checks
	# (attack_range + 0.2, +-75 degrees) — the drawing and the
	# hit test are the same shape, no forward offset, no padding.
	var s: float = radius / 1.3
	mi.scale = Vector3.ONE * s
	mi.global_position = e.global_position + Vector3(0, 1.1, 0)
	mi.look_at(mi.global_position + facing, Vector3.UP)
	mi.rotate_object_local(Vector3.RIGHT, PI * 0.42)
	_fx.append({"node": mi, "vel": Vector3.ZERO, "life": 0.18, "max": 0.18, "kind": "slash", "alpha": 0.85, "mat": sm})

func spawn_lightning(from_pos: Vector3, to_pos: Vector3) -> void:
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
		host.add_child(mi)
		mi.global_position = (a + b) * 0.5
		mi.look_at(b, Vector3.UP)
		_fx.append({"node": mi, "vel": Vector3.ZERO, "life": 0.16, "max": 0.16, "kind": "static", "alpha": 1.0})

func spawn_ember_burst(pos: Vector3) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = randi()
	for i in 14:
		var mi := MeshInstance3D.new()
		mi.mesh = _bone_mesh
		mi.material_override = _mat(Color(1.0, 0.5, 0.14, 1.0))
		host.add_child(mi)
		mi.global_position = pos + Vector3(0, 1.0, 0)
		var vel := Vector3(rng.randf_range(-3.6, 3.6), rng.randf_range(2.0, 5.2), rng.randf_range(-3.6, 3.6))
		_fx.append({"node": mi, "vel": vel, "life": 0.7, "max": 0.7, "kind": "spark", "alpha": 1.0})

func spawn_parry_burst(pos: Vector3) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = randi()
	for i in 10:
		var mi := MeshInstance3D.new()
		mi.mesh = _bone_mesh
		mi.material_override = _mat(Color(1.0, 0.84, 0.3, 1.0))
		host.add_child(mi)
		mi.global_position = pos + Vector3(0, 1.1, 0)
		var vel := Vector3(rng.randf_range(-3.2, 3.2), rng.randf_range(1.5, 4.2), rng.randf_range(-3.2, 3.2))
		_fx.append({"node": mi, "vel": vel, "life": 0.4, "max": 0.4, "kind": "spark", "alpha": 1.0})

func spawn_wound_sparks(pos: Vector3) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = randi()
	for i in 3:
		var mi := MeshInstance3D.new()
		mi.mesh = _bone_mesh
		mi.material_override = _mat(Color(0.62, 0.3, 0.95, 1.0))
		host.add_child(mi)
		mi.global_position = pos + Vector3(rng.randf_range(-0.6, 0.6), rng.randf_range(0.6, 1.8), rng.randf_range(-0.6, 0.6))
		var vel := Vector3(rng.randf_range(-1.2, 1.2), rng.randf_range(0.8, 2.2), rng.randf_range(-1.2, 1.2))
		_fx.append({"node": mi, "vel": vel, "life": 0.45, "max": 0.45, "kind": "spark", "alpha": 1.0})

func spawn_bone_burst(pos: Vector3) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = randi()
	for i in 6:
		var mi := MeshInstance3D.new()
		mi.mesh = _bone_mesh
		mi.material_override = _mat(Color(0.93, 0.91, 0.84, 1.0))
		host.add_child(mi)
		mi.global_position = pos + Vector3(0, 0.8, 0)
		var vel := Vector3(rng.randf_range(-2.6, 2.6), rng.randf_range(2.0, 4.6), rng.randf_range(-2.6, 2.6))
		_fx.append({"node": mi, "vel": vel, "life": 0.5, "max": 0.5, "kind": "spark", "alpha": 1.0})

func spawn_dust(pos: Vector3) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = randi()
	for i in 7:
		var mi := _take_streak(Color(0.72, 0.66, 0.55, 0.45))
		if mi == null:
			return
		mi.global_position = pos + Vector3(rng.randf_range(-0.3, 0.3), 0.15, rng.randf_range(-0.3, 0.3))
		var vel := Vector3(rng.randf_range(-1.4, 1.4), rng.randf_range(0.4, 1.2), rng.randf_range(-1.4, 1.4))
		_orient_streak(mi, vel)
		_fx.append({"node": mi, "vel": vel, "life": 0.35, "max": 0.35, "kind": "streak", "alpha": 0.45, "mat": mi.material_override, "pooled": true})

## Per-frame transient-fx tick (was the tail of CombatVfx._process).
func tick(delta: float) -> void:
	for i in range(_fx.size() - 1, -1, -1):
		var fx: Dictionary = _fx[i]
		fx["life"] = float(fx["life"]) - delta
		var node: Node3D = fx["node"]
		if float(fx["life"]) <= 0.0:
			if fx.get("pooled") == true:
				_release_streak(node as MeshInstance3D)
			else:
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
			if fx["kind"] == "streak":
				_orient_streak(node as MeshInstance3D, vel)
		var frac: float = clampf(float(fx["life"]) / float(fx["max"]), 0.0, 1.0)
		var mat = fx.get("mat")
		if mat is ShaderMaterial:
			(mat as ShaderMaterial).set_shader_parameter("fade", frac)
		elif mat is StandardMaterial3D:
			(mat as StandardMaterial3D).albedo_color.a = float(fx["alpha"]) * frac
		else:
			var nm = node.material_override
			if nm is StandardMaterial3D:
				(nm as StandardMaterial3D).albedo_color.a = float(fx["alpha"]) * frac
