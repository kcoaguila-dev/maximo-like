class_name GoldShockwaveRing
extends Node3D
## Brief expanding golden ring for the Gold Armor plunge shockwave.
## Purely visual: damage is resolved by PlayerCombat.gold_shockwave.

var radius_max: float = 2.4
var color: Color = Color(1.0, 0.8, 0.25)
var duration: float = 0.35
var _life: float = 0.0
var _mat: StandardMaterial3D

func _ready() -> void:
	_mat = StandardMaterial3D.new()
	_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_mat.albedo_color = Color(color.r, color.g, color.b, 0.85)
	_mat.emission_enabled = true
	_mat.emission = color
	_mat.emission_energy_multiplier = 1.6
	_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var mi := MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = 0.9
	torus.outer_radius = 1.0
	torus.rings = 32
	torus.ring_segments = 8
	mi.mesh = torus
	mi.material_override = _mat
	add_child(mi)
	scale = Vector3(0.3, 1.0, 0.3)

func _process(delta: float) -> void:
	_life += delta
	var t: float = clampf(_life / duration, 0.0, 1.0)
	var r: float = lerpf(0.3, radius_max, t)
	scale = Vector3(r, 1.0, r)
	_mat.albedo_color.a = 0.85 * (1.0 - t)
	if t >= 1.0:
		queue_free()
