class_name BurningGroundRing
extends Node3D
## Cinder Quake synergy (Phase C): the burning ground a Quake
## Plunge leaves behind when the Flameblade is also owned. A
## flat ember disc that lives cfg.cinder_quake_duration seconds
## and ticks fire damage onto every enemy standing in it. The
## Quake shockwave itself stays in PlayerRelics.quake_shockwave;
## this node owns only the lingering burn (damage + visual).

var radius: float = 3.8
var tick_damage: int = 6
var tick_interval: float = 0.5
var duration: float = 2.5

var _owner = null
var _life: float = 0.0
var _next_tick: float = 0.0
var _mat: StandardMaterial3D
var _rim_mat: StandardMaterial3D

func setup(owner_player, p_radius: float, p_tick_damage: int, p_tick_interval: float, p_duration: float) -> void:
	_owner = owner_player
	radius = p_radius
	tick_damage = p_tick_damage
	tick_interval = p_tick_interval
	duration = p_duration
	_next_tick = tick_interval

func _ready() -> void:
	# Ember disc: a flat, unshaded, additive-tinted cylinder so
	# it reads as burning ground, not a platform (no collision).
	_mat = StandardMaterial3D.new()
	_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_mat.albedo_color = Color(0.95, 0.38, 0.08, 0.34)
	_mat.emission_enabled = true
	_mat.emission = Color(1.0, 0.45, 0.10)
	_mat.emission_energy_multiplier = 1.3
	_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var disc := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 1.0
	cyl.bottom_radius = 1.0
	cyl.height = 0.04
	cyl.radial_segments = 40
	disc.mesh = cyl
	disc.material_override = _mat
	add_child(disc)
	# Bright rim, same torus trick as the Gold shockwave ring.
	_rim_mat = StandardMaterial3D.new()
	_rim_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_rim_mat.albedo_color = Color(1.0, 0.55, 0.15, 0.8)
	_rim_mat.emission_enabled = true
	_rim_mat.emission = Color(1.0, 0.5, 0.12)
	_rim_mat.emission_energy_multiplier = 1.8
	_rim_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var rim := MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = 0.92
	torus.outer_radius = 1.0
	torus.rings = 40
	torus.ring_segments = 8
	rim.mesh = torus
	rim.material_override = _rim_mat
	add_child(rim)
	scale = Vector3(radius, 1.0, radius)

func _physics_process(delta: float) -> void:
	_life += delta
	if _life >= _next_tick:
		_next_tick += tick_interval
		_tick()
	if _life >= duration:
		queue_free()

func _process(_delta: float) -> void:
	# Ember pulse + a fade across the last half second.
	var pulse: float = 0.85 + 0.3 * sin(_life * 9.0)
	_mat.emission_energy_multiplier = 1.3 * pulse
	var fade: float = clampf((duration - _life) / 0.5, 0.0, 1.0)
	_mat.albedo_color.a = 0.34 * fade
	_rim_mat.albedo_color.a = 0.8 * fade

func _tick() -> void:
	if _owner == null or not is_instance_valid(_owner):
		return
	var center2 := Vector2(global_position.x, global_position.z)
	for e in get_tree().get_nodes_in_group("enemies"):
		if e.get("dead") == true:
			continue
		if center2.distance_to(Vector2(e.global_position.x, e.global_position.z)) <= radius:
			if e.take_hit(tick_damage, global_position, {"heavy": false, "plunge": false, "fire": true}):
				PlayerCombat.reward_kill(_owner, e)
