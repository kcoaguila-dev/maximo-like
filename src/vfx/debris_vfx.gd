class_name DebrisVfx
extends RefCounted
## Debris component of CombatVfx (Phase E split): physical
## pieces simulated by the debris system — KayKit bone/skull
## debris on skeleton deaths and the armor-strip plate shards
## — tumbling, bouncing once or twice, then fading out. The
## debris list itself stays on the host facade
## (CombatVfx._debris, read by the suites); spawned nodes are
## added to the host so its child counts keep their meaning.

const BONE_SCENES: Array = [
	preload("res://assets/packs/halloween/gltf/skull.gltf"),
	preload("res://assets/packs/halloween/gltf/bone_A.gltf"),
	preload("res://assets/packs/halloween/gltf/bone_B.gltf"),
]
## Armor-strip shards wear the lost tier's metal color.
const SHARD_COLORS: Array = [Color(0.35, 0.35, 0.40), Color(1.0, 0.55, 0.18),
		Color(0.85, 0.90, 1.0), Color(1.0, 0.82, 0.32)]

var host = null  # CombatVfx (untyped: avoids a cyclic class ref)

func spawn_bone_debris(pos: Vector3) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = randi()
	var picks: Array = [0, 1, 2, 1, 2, 1]  # skull + bones mix
	for pick in picks:
		var piece: Node3D = BONE_SCENES[pick].instantiate()
		host.add_child(piece)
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
		if float(d["life"]) < 0.4:
			var a: float = clampf(float(d["life"]) / 0.4, 0.0, 1.0)
			for m in d["mats"]:
				m.albedo_color.a = a

func spawn_armor_shards(pos: Vector3, lost_tier: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = randi()
	var plate := BoxMesh.new()
	plate.size = Vector3(0.24, 0.04, 0.30)
	var col: Color = SHARD_COLORS[clampi(lost_tier, 0, 3)]
	for i in host.cfg.armor_shard_count:
		var mi := MeshInstance3D.new()
		mi.mesh = plate
		var m := StandardMaterial3D.new()
		m.albedo_color = col
		m.metallic = 0.6
		m.roughness = 0.35
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mi.material_override = m
		host.add_child(mi)
		mi.global_position = pos + Vector3(rng.randf_range(-0.3, 0.3), 1.1, rng.randf_range(-0.3, 0.3))
		mi.rotation = Vector3(rng.randf() * TAU, rng.randf() * TAU, rng.randf() * TAU)
		host._debris.append({
			"node": mi, "mats": [m],
			"vel": Vector3(rng.randf_range(-2.6, 2.6), rng.randf_range(2.6, 4.6), rng.randf_range(-2.6, 2.6)),
			"axis": Vector3(rng.randf_range(-1, 1), rng.randf_range(-1, 1), rng.randf_range(-1, 1)).normalized(),
			"spin": rng.randf_range(5.0, 10.0),
			"floor_y": pos.y, "life": 1.6})
