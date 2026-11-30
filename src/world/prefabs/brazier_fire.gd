extends Node3D
## Particle fire for pack brazier/torch visuals: a billboard-quad
## CPUParticles3D flame + rising embers + a flickering amber OmniLight
## (torch_flicker.gd). Replaces the old solid-cone flames banished by
## the v2 style pass. Instance it at a brazier bowl / torch head and
## set flame_scale for torches (0.6) vs braziers (1.0).

@export var flame_scale: float = 1.0

func _ready() -> void:
	var light := $Light as OmniLight3D
	light.omni_range = 6.5 * flame_scale
	light.position.y = 0.35 * flame_scale
	_configure_flame($Flame as CPUParticles3D)
	_configure_embers($Embers as CPUParticles3D)

func _flame_quad(size: float, energy: float) -> QuadMesh:
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	mat.albedo_color = Color(1.0, 0.62, 0.18, 0.9)
	mat.emission_enabled = true
	mat.emission = Color(1.0, 0.5, 0.1)
	mat.emission_energy_multiplier = energy
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	var quad := QuadMesh.new()
	quad.size = Vector2(size, size)
	quad.material = mat
	return quad

func _ramp(points: Array) -> Gradient:
	var grad := Gradient.new()
	var offsets := PackedFloat32Array()
	var colors := PackedColorArray()
	for p in points:
		offsets.append(p[0])
		colors.append(p[1])
	grad.offsets = offsets
	grad.colors = colors
	return grad

func _configure_flame(p: CPUParticles3D) -> void:
	var s := flame_scale
	p.amount = 22
	p.lifetime = 0.55
	p.emitting = true
	p.local_coords = false
	p.direction = Vector3(0, 1, 0)
	p.spread = 14.0
	p.gravity = Vector3(0, 0.55, 0)
	p.initial_velocity_min = 0.9 * s
	p.initial_velocity_max = 1.3 * s
	p.damping_min = 0.3
	p.damping_max = 0.6
	p.scale_amount_min = 0.7
	p.scale_amount_max = 1.15
	p.color_ramp = _ramp([
		[0.0, Color(1.0, 0.78, 0.30, 0.95)],
		[0.45, Color(1.0, 0.50, 0.12, 0.85)],
		[1.0, Color(0.85, 0.18, 0.02, 0.0)],
	])
	p.mesh = _flame_quad(0.42 * s, 2.6)

func _configure_embers(p: CPUParticles3D) -> void:
	var s := flame_scale
	p.amount = 10
	p.lifetime = 1.5
	p.emitting = true
	p.local_coords = false
	p.direction = Vector3(0, 1, 0)
	p.spread = 26.0
	p.gravity = Vector3(0, 0.5, 0)
	p.initial_velocity_min = 0.5 * s
	p.initial_velocity_max = 0.9 * s
	p.scale_amount_min = 0.6
	p.scale_amount_max = 1.0
	p.color_ramp = _ramp([
		[0.0, Color(1.0, 0.66, 0.24, 1.0)],
		[1.0, Color(1.0, 0.4, 0.08, 0.0)],
	])
	p.mesh = _flame_quad(0.07 * s, 3.2)
