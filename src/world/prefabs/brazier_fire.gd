extends Node3D
## Particle fire for pack brazier/torch visuals: a billboard-quad
## CPUParticles3D flame + rising embers + a flickering amber OmniLight
## (torch_flicker.gd). Replaces the old solid-cone flames banished by
## the v2 style pass. Instance it at a brazier bowl / torch head and
## set flame_scale for torches (0.6) vs braziers (1.0).

@export var flame_scale: float = 1.0
## Lit state (Phase C): placed fires burn by default; an unlit
## brazier is dark until an ignited shield disc passes and
## lights it. Group "brazier" is how the disc finds us.
var lit: bool = true

func _ready() -> void:
	add_to_group("brazier")
	var light := $Light as OmniLight3D
	light.omni_range = 6.5 * flame_scale
	light.position.y = 0.35 * flame_scale
	_configure_flame($Flame as CPUParticles3D)
	_configure_embers($Embers as CPUParticles3D)
	_apply_lit()

func _apply_lit() -> void:
	($Flame as CPUParticles3D).emitting = lit
	($Embers as CPUParticles3D).emitting = lit
	($Light as OmniLight3D).visible = lit

func ignite() -> void:
	if lit:
		return
	lit = true
	_apply_lit()

func _flame_quad(size: float) -> QuadMesh:
	# Soft additive sprite: radial teardrop texture, no depth write —
	# overlapping particles melt into one flame instead of stacking
	# into the hard orange blocks the flat quads produced.
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_texture = load("res://assets/textures/flame_soft.png")
	mat.albedo_color = Color(1.0, 1.0, 1.0, 0.85)
	var quad := QuadMesh.new()
	quad.size = Vector2(size, size)
	quad.material = mat
	return quad

func _taper_curve() -> Curve:
	var c := Curve.new()
	c.add_point(Vector2(0.0, 0.5))
	c.add_point(Vector2(0.35, 1.0))
	c.add_point(Vector2(1.0, 0.12))
	return c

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
	p.scale_amount_curve = _taper_curve()
	p.color_ramp = _ramp([
		[0.0, Color(1.0, 0.80, 0.34, 0.95)],
		[0.45, Color(1.0, 0.50, 0.12, 0.8)],
		[1.0, Color(0.85, 0.18, 0.02, 0.0)],
	])
	p.mesh = _flame_quad(0.40 * s)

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
	p.mesh = _flame_quad(0.06 * s)
