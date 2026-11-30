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
var _bone_mesh: BoxMesh
var _reticle: Node3D
var _reticle_time: float = 0.0
var _arc_mesh: ArrayMesh = null
# Phase D: pooled slash-arc ShaderMaterials, pooled spark
# streaks, and the two-light impact flasher. Pools are built
# once in _ready; the hit path only checks nodes out and in.
var _arc_mats: Array = []
var _arc_next: int = 0
var _spark_pool: Node3D
var _flasher: ImpactFlasher

func _ready() -> void:
	add_to_group("combat_vfx")
	cfg = load("res://config/tuning.tres")
	_bone_mesh = BoxMesh.new()
	_bone_mesh.size = Vector3(0.16, 0.16, 0.16)
	_build_arc_pool()
	_build_spark_pool()
	_flasher = ImpactFlasher.new()
	_flasher.name = "ImpactFlasher"
	add_child(_flasher)
	_flasher.setup(cfg)
	var ps: Array = get_tree().get_nodes_in_group("player")
	if ps.size() == 0:
		# Stage tree order readies CombatVfx BEFORE the Player
		# (enemies likewise fill their group in their own
		# _ready), so the hookup retries deferred — the same
		# pattern as the AudioManager. Without it the whole
		# VFX layer stays dead in the real stage: no slash
		# arcs, no loot fountains, no reticle (caught by the
		# Phase D capture pass, 2026-12-01).
		_wire_world.call_deferred()
		return
	_wire_world()

func _wire_world() -> void:
	if _player != null:
		return
	var ps: Array = get_tree().get_nodes_in_group("player")
	if ps.size() == 0:
		return
	_player = ps[0]
	_last_tier = _player.armor.tier
	_player.swing_performed.connect(_on_swing)
	_player.hit_landed.connect(func(pos: Vector3, _h: bool, _p: bool) -> void: _spawn_sparks(pos))
	_player.parry_landed.connect(func(pos: Vector3) -> void: _spawn_parry_burst(pos))
	# Impact light pulses (Phase D): parry gold rides the
	# existing parry signal; storm cyan the arc signal; flame
	# amber the presentation-only flame_hit_landed, emitted by
	# PlayerCombat precisely so VFX never reads relic state.
	_player.parry_landed.connect(func(pos: Vector3) -> void:
		_flash_at(pos + Vector3(0, 1.1, 0), cfg.impact_flash_parry_color))
	_player.storm_arc.connect(func(_a: Vector3, b: Vector3) -> void:
		_flash_at(b, cfg.impact_flash_storm_color))
	if _player.has_signal("flame_hit_landed"):
		_player.flame_hit_landed.connect(func(pos: Vector3) -> void:
			_flash_at(pos, cfg.impact_flash_flame_color))
	_player.spin_slash_performed.connect(_on_spin_slash)
	_player.plunge_bounced.connect(func(pos: Vector3) -> void: _spawn_sparks(pos))
	_player.armor_changed.connect(_on_armor_changed)
	_player.mantle_landed.connect(_spawn_dust)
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
	_reticle = _build_reticle()
	add_child(_reticle)

## Gothic lock-on reticle (Phase D): a bronze diamond frame with
## a chevron beneath, built from thin bars — replaces the
## spinning red torus. It pulses gently (see _process) and
## billboards toward the camera so it reads from any angle.
func _build_reticle() -> Node3D:
	var root := Node3D.new()
	root.name = "LockReticle"
	var rmat := _mat(Color(1.0, 0.72, 0.28, 0.95))
	rmat.cull_mode = BaseMaterial3D.CULL_DISABLED
	var edge := BoxMesh.new()
	edge.size = Vector3(0.51, 0.05, 0.05)
	var corners: Array = [
		[Vector3(0.18, 0.18, 0), -PI / 4.0], [Vector3(0.18, -0.18, 0), PI / 4.0],
		[Vector3(-0.18, -0.18, 0), -PI / 4.0], [Vector3(-0.18, 0.18, 0), PI / 4.0]]
	for c in corners:
		var bar := MeshInstance3D.new()
		bar.mesh = edge
		bar.material_override = rmat
		bar.position = c[0]
		bar.rotation.z = c[1]
		bar.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(bar)
	var chev := BoxMesh.new()
	chev.size = Vector3(0.27, 0.05, 0.05)
	for sgn in [-1.0, 1.0]:
		var bar2 := MeshInstance3D.new()
		bar2.mesh = chev
		bar2.material_override = rmat
		bar2.position = Vector3(0.11 * sgn, -0.62, 0)
		bar2.rotation.z = -0.59 * sgn
		bar2.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(bar2)
	root.visible = false
	return root

func _flash_at(pos: Vector3, color: Color) -> void:
	if _flasher != null and cfg != null:
		_flasher.flash(pos, color, cfg.impact_flash_seconds)

## Slash-arc materials: a small round-robin pool of
## ShaderMaterials on the shared slash_arc shader, so a swing
## never allocates a material — it just re-tints the next one.
func _build_arc_pool() -> void:
	var arc_shader: Shader = load("res://assets/slash_arc.gdshader")
	for i in cfg.vfx_arc_pool_size:
		var sm := ShaderMaterial.new()
		sm.shader = arc_shader
		_arc_mats.append(sm)

func _next_arc_mat(color: Color) -> ShaderMaterial:
	var m: ShaderMaterial = _arc_mats[_arc_next]
	_arc_next = (_arc_next + 1) % _arc_mats.size()
	m.set_shader_parameter("arc_color", color)
	m.set_shader_parameter("fade", 1.0)
	return m

## Spark streak pool: elongated soft quads, each with its own
## material (per-spark alpha fade), parked invisible under a
## holder node. Spawning checks one out to the VFX root;
## expiry checks it back in — child counts on the root stay
## meaningful for the leak checks.
func _build_spark_pool() -> void:
	_spark_pool = Node3D.new()
	_spark_pool.name = "SparkPool"
	add_child(_spark_pool)
	var quad := QuadMesh.new()
	quad.size = Vector2(0.055, 0.36)
	var tex: Texture2D = load("res://assets/textures/flame_soft.png")
	for i in cfg.vfx_spark_pool_size:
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
		_spark_pool.add_child(mi)

func _take_streak(color: Color) -> MeshInstance3D:
	if _spark_pool == null or _spark_pool.get_child_count() == 0:
		return null
	var mi: MeshInstance3D = _spark_pool.get_child(0)
	_spark_pool.remove_child(mi)
	add_child(mi)
	(mi.material_override as StandardMaterial3D).albedo_color = color
	mi.visible = true
	return mi

func _release_streak(mi: MeshInstance3D) -> void:
	remove_child(mi)
	mi.visible = false
	_spark_pool.add_child(mi)

## Stretch a streak quad along its velocity, rolled to face the
## camera around the flight axis — a motion line, not a cube.
func _orient_streak(mi: MeshInstance3D, vel: Vector3) -> void:
	if vel.length() < 0.2:
		return
	var y: Vector3 = vel.normalized()
	var to_cam: Vector3 = Vector3.UP
	var cam: Camera3D = get_viewport().get_camera_3d() if get_viewport() else null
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

## Curved slash-arc band (built once): a crescent strip in the XY
## plane, inner r 0.8 / outer r 1.3, spanning +-75 degrees — the
## exact half-angle of the melee hit cones it visualises.
func _get_arc_mesh() -> ArrayMesh:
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
	var sm := _next_arc_mat(color)
	mi.material_override = sm
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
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
	_fx.append({"node": mi, "vel": Vector3.ZERO, "life": 0.14, "max": 0.14, "kind": "slash", "alpha": color.a, "mat": sm})

## Shared streak burst (Phase D): checks pooled velocity-aligned
## quads out of the spark pool — no allocation on the hit path.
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

## Metallic CLANG sparks: a tight burst of pale steel streaks when
## a hit is deflected (Boneguard shield, Warden guard, crow hover).
func spawn_clang(pos: Vector3) -> void:
	_burst_streaks(pos, Color(0.78, 0.86, 1.0, 1.0), 8, 3.4, 0.8, 3.6, 0.2)

func _spawn_sparks(pos: Vector3) -> void:
	# Flameblade hits throw fiery sparks instead of pale steel.
	var fiery: bool = _player != null and _player.relics != null \
		and _player.relics.has(RelicState.FLAMEBLADE)
	var col := Color(1.0, 0.55, 0.15, 1.0) if fiery else Color(0.93, 0.91, 0.84, 1.0)
	_burst_streaks(pos + Vector3(0, 0.6, 0), col, 9 if fiery else 6, 2.2, 1.5, 4.2, 0.25)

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
	var sm := _next_arc_mat(Color(0.88, 0.16, 0.12, 0.85))
	mi.material_override = sm
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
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
	_fx.append({"node": mi, "vel": Vector3.ZERO, "life": 0.18, "max": 0.18, "kind": "slash", "alpha": 0.85, "mat": sm})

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
		if tier < _last_tier:
			# Armor strip (Phase B): the lost tier's plates burst
			# off the knight and tumble to the ground.
			_spawn_armor_shards(_player.global_position, _last_tier)
	_last_tier = tier

## Dust puff where a mantle lands (Phase B): a low, slow ring of
## pale grit kicked up by the boots.
func _spawn_dust(pos: Vector3) -> void:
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

## Armor-strip shards (Phase B): cfg.armor_shard_count thin plates
## in the lost tier's metal, simulated by the debris system
## (tumble, bounce, fade) exactly like the skeleton bones.
const SHARD_COLORS: Array = [Color(0.35, 0.35, 0.40), Color(1.0, 0.55, 0.18),
		Color(0.85, 0.90, 1.0), Color(1.0, 0.82, 0.32)]

func _spawn_armor_shards(pos: Vector3, lost_tier: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = randi()
	var plate := BoxMesh.new()
	plate.size = Vector3(0.24, 0.04, 0.30)
	var col: Color = SHARD_COLORS[clampi(lost_tier, 0, 3)]
	for i in cfg.armor_shard_count:
		var mi := MeshInstance3D.new()
		mi.mesh = plate
		var m := StandardMaterial3D.new()
		m.albedo_color = col
		m.metallic = 0.6
		m.roughness = 0.35
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mi.material_override = m
		add_child(mi)
		mi.global_position = pos + Vector3(rng.randf_range(-0.3, 0.3), 1.1, rng.randf_range(-0.3, 0.3))
		mi.rotation = Vector3(rng.randf() * TAU, rng.randf() * TAU, rng.randf() * TAU)
		_debris.append({
			"node": mi, "mats": [m],
			"vel": Vector3(rng.randf_range(-2.6, 2.6), rng.randf_range(2.6, 4.6), rng.randf_range(-2.6, 2.6)),
			"axis": Vector3(rng.randf_range(-1, 1), rng.randf_range(-1, 1), rng.randf_range(-1, 1)).normalized(),
			"spin": rng.randf_range(5.0, 10.0),
			"floor_y": pos.y, "life": 1.6})

func _process(delta: float) -> void:
	if _reticle:
		var tgt = null
		if _player and _player.rig:
			tgt = _player.rig.lock_target
		if tgt and is_instance_valid(tgt) and tgt.get("dead") != true:
			_reticle.visible = true
			_reticle.global_position = tgt.global_position + Vector3(0, 2.25, 0)
			# Gentle pulse instead of the old torus spin, and the
			# diamond billboards so it reads from every angle.
			_reticle_time += delta
			var s: float = 1.0 + 0.07 * sin(_reticle_time * 4.2)
			_reticle.scale = Vector3.ONE * s
			var cam: Camera3D = get_viewport().get_camera_3d() if get_viewport() else null
			if cam != null and cam.global_position.distance_squared_to(_reticle.global_position) > 0.04:
				_reticle.look_at(cam.global_position, Vector3.UP)
				_reticle.rotate_y(PI)  # diamond plane faces +Z; look_at aims -Z
		else:
			_reticle.visible = false
	_update_debris(delta)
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
