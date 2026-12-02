class_name DebrisVfx
extends RefCounted
## Debris component of CombatVfx (Phase E split): physical
## pieces simulated by the debris system — KayKit bone/skull
## debris on skeleton deaths and the armor-strip plate shards
## — tumbling, bouncing once or twice, then fading out. The
## debris list itself stays on the host facade
## (CombatVfx._debris, read by the suites); spawned nodes are
## added to the host so its child counts keep their meaning.
##
## Perf (2026-12-02): kills and armor strips are exactly the
## frames that must not hitch, so nothing here allocates on
## the hot path beyond the piece nodes themselves. The bone
## scenes are taken apart ONCE into cached (mesh, material,
## local transform) parts; a kill then builds plain
## MeshInstance3Ds and duplicates at most one fade material
## per source material per kill (a kill's pieces share a
## lifetime, so they fade in sync anyway). Armor shards share
## one static BoxMesh and one material per tier for the whole
## session, and shrink away instead of fading — zero runtime
## material allocations, zero TRANSPARENCY shader-variant
## flips on WebGL2.

const BONE_SCENES: Array = [
	preload("res://assets/packs/halloween/gltf/skull.gltf"),
	preload("res://assets/packs/halloween/gltf/bone_A.gltf"),
	preload("res://assets/packs/halloween/gltf/bone_B.gltf"),
]
## Armor-strip shards wear the lost tier's metal color.
const SHARD_COLORS: Array = [Color(0.35, 0.35, 0.40), Color(1.0, 0.55, 0.18),
		Color(0.85, 0.90, 1.0), Color(1.0, 0.82, 0.32)]

static var _bone_cache: Array = []
static var _plate_mesh: BoxMesh = null
static var _shard_mats: Dictionary = {}

var host = null  # CombatVfx (untyped: avoids a cyclic class ref)

static func _build_bone_cache() -> void:
	for scene in BONE_SCENES:
		var inst: Node = (scene as PackedScene).instantiate()
		var parts: Array = []
		_collect_parts(inst, Transform3D.IDENTITY, parts)
		_bone_cache.append(parts)
		inst.free()

static func _collect_parts(n: Node, xf: Transform3D, out: Array) -> void:
	var cur := xf
	if n is Node3D:
		cur = xf * (n as Node3D).transform
	if n is MeshInstance3D:
		var mi := n as MeshInstance3D
		out.append([mi.mesh, mi.get_active_material(0), cur])
	for c in n.get_children():
		_collect_parts(c, cur, out)

static func _plate() -> BoxMesh:
	if _plate_mesh == null:
		_plate_mesh = BoxMesh.new()
		_plate_mesh.size = Vector3(0.24, 0.04, 0.30)
	return _plate_mesh

static func _shard_mat(tier: int) -> StandardMaterial3D:
	var key: int = clampi(tier, 0, 3)
	if not _shard_mats.has(key):
		var m := StandardMaterial3D.new()
		m.albedo_color = SHARD_COLORS[key]
		m.metallic = 0.6
		m.roughness = 0.35
		_shard_mats[key] = m
	return _shard_mats[key]

func spawn_bone_debris(pos: Vector3) -> void:
	if _bone_cache.is_empty():
		_build_bone_cache()
	var rng := RandomNumberGenerator.new()
	rng.seed = randi()
	var picks: Array = [0, 1, 2, 1, 2, 1]  # skull + bones mix
	# One fade-material duplicate per source material per
	# kill, shared by every piece of this kill.
	var kill_mats: Dictionary = {}
	for pick in picks:
		var piece := Node3D.new()
		host.add_child(piece)
		var mats: Array = []
		for part in _bone_cache[pick]:
			var mi := MeshInstance3D.new()
			mi.mesh = part[0]
			var src: Material = part[1]
			if src is StandardMaterial3D:
				if not kill_mats.has(src):
					var dup: StandardMaterial3D = src.duplicate()
					dup.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
					kill_mats[src] = dup
				mi.material_override = kill_mats[src]
				if not mats.has(kill_mats[src]):
					mats.append(kill_mats[src])
			mi.transform = part[2]
			piece.add_child(mi)
		piece.global_position = pos + Vector3(rng.randf_range(-0.25, 0.25), 0.9, rng.randf_range(-0.25, 0.25))
		piece.scale = Vector3.ONE * rng.randf_range(0.55, 0.85)
		piece.rotation = Vector3(rng.randf() * TAU, rng.randf() * TAU, rng.randf() * TAU)
		host._debris.append({
			"node": piece, "mats": mats,
			"vel": Vector3(rng.randf_range(-2.8, 2.8), rng.randf_range(3.2, 5.6), rng.randf_range(-2.8, 2.8)),
			"axis": Vector3(rng.randf_range(-1, 1), rng.randf_range(-1, 1), rng.randf_range(-1, 1)).normalized(),
			"spin": rng.randf_range(4.0, 9.0),
			"floor_y": pos.y, "life": 2.2})

func tick(delta: float) -> void:
	for i in range(host._debris.size() - 1, -1, -1):
		var d: Dictionary = host._debris[i]
		d["life"] = float(d["life"]) - delta
		var node: Node3D = d["node"]
		if float(d["life"]) <= 0.0:
			node.queue_free()
			host._debris.remove_at(i)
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
		if d.has("shrink"):
			# Shards wear a SHARED material (no per-piece
			# alpha), so they leave by shrinking over the
			# last 0.35 s instead of fading.
			if float(d["life"]) < 0.35:
				var s: float = clampf(float(d["life"]) / 0.35, 0.0, 1.0)
				node.scale = (d["s0"] as Vector3) * s
		elif float(d["life"]) < 0.4:
			var a: float = clampf(float(d["life"]) / 0.4, 0.0, 1.0)
			for m in d["mats"]:
				m.albedo_color.a = a

func spawn_armor_shards(pos: Vector3, lost_tier: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = randi()
	var plate: BoxMesh = _plate()
	var mat: StandardMaterial3D = _shard_mat(lost_tier)
	for i in host.cfg.armor_shard_count:
		var mi := MeshInstance3D.new()
		mi.mesh = plate
		mi.material_override = mat
		host.add_child(mi)
		mi.global_position = pos + Vector3(rng.randf_range(-0.3, 0.3), 1.1, rng.randf_range(-0.3, 0.3))
		mi.rotation = Vector3(rng.randf() * TAU, rng.randf() * TAU, rng.randf() * TAU)
		host._debris.append({
			"node": mi, "mats": [], "shrink": true, "s0": Vector3.ONE,
			"vel": Vector3(rng.randf_range(-2.6, 2.6), rng.randf_range(2.6, 4.6), rng.randf_range(-2.6, 2.6)),
			"axis": Vector3(rng.randf_range(-1, 1), rng.randf_range(-1, 1), rng.randf_range(-1, 1)).normalized(),
			"spin": rng.randf_range(5.0, 10.0),
			"floor_y": pos.y, "life": 1.6})
