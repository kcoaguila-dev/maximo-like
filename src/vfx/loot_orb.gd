class_name LootOrb
extends MeshInstance3D
## Physical loot visual only — gold/spirit accounting stays instant in
## gameplay code so tests remain deterministic. The orb pops out of a
## kill or shatter, bounces once on the floor, then magnet-vacuums
## into the player and frees itself with a soft pickup chime.

var kind: String = "gold"
var vel: Vector3 = Vector3.ZERO
var floor_y: float = 0.0
var age: float = 0.0
var bounced: bool = false
var target = null

static var _mesh: SphereMesh
static var _mats: Dictionary = {}

func setup(p_kind: String, from_pos: Vector3, ground_y: float, player) -> void:
	kind = p_kind
	target = player
	floor_y = ground_y
	global_position = from_pos + Vector3(0, 0.9, 0)
	var rng := RandomNumberGenerator.new()
	rng.seed = randi()
	vel = Vector3(rng.randf_range(-1.6, 1.6), rng.randf_range(3.2, 4.6), rng.randf_range(-1.6, 1.6))
	if _mesh == null:
		_mesh = SphereMesh.new()
		_mesh.radius = 0.11
		_mesh.height = 0.22
		_mesh.radial_segments = 10
		_mesh.rings = 6
	if not _mats.has(kind):
		var c: Color = Color(1.0, 0.8, 0.25) if kind == "gold" else Color(0.3, 0.95, 1.0)
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.albedo_color = c
		m.emission_enabled = true
		m.emission = c
		m.emission_energy_multiplier = 1.6
		_mats[kind] = m
	mesh = _mesh
	material_override = _mats[kind]

func _physics_process(delta: float) -> void:
	age += delta
	if target == null or not is_instance_valid(target):
		queue_free()
		return
	if age < 0.55:
		vel.y -= 16.0 * delta
		global_position += vel * delta
		if global_position.y < floor_y + 0.12:
			global_position.y = floor_y + 0.12
			if not bounced:
				bounced = true
				vel.y = absf(vel.y) * 0.35
				vel.x *= 0.6
				vel.z *= 0.6
			else:
				vel.y = 0.0
	else:
		var to: Vector3 = target.global_position + Vector3(0, 1.0, 0) - global_position
		if to.length() < 0.55:
			var am = get_tree().get_first_node_in_group("audio_manager")
			if am and am.has_method("play"):
				am.play("pickup")
			queue_free()
			return
		vel = vel.lerp(to.normalized() * 11.0, clampf(delta * 7.0, 0.0, 1.0))
		global_position += vel * delta
