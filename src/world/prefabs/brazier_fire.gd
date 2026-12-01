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

## Proximity emission gate (2026-12-01, WebGL P0): the web
## build has a hard render ceiling — with all ~34 braziers
## emitting at once, the full stage + player + enemies crossed
## it and the viewport drew nothing. Flames/embers only emit
## while the player is near (the light stays on, so a lit
## brazier still glows from afar); hysteresis avoids flicker.
const EMIT_ON_DIST := 26.0
const EMIT_OFF_DIST := 32.0
## Second gate, web-only (2026-12-01, P0 round two): the
## omni lights themselves. ~34 always-on omnis tax every lit
## fragment in range; on web, a brazier's light only burns
## while the player is within the light radius (the emissive
## bowl still reads at a distance in the fog). Desktop keeps
## every light, as shipped. Round three (2026-12-02): the web
## radius tightened 34/40 -> 16/20 so WebGL2 stays well under
## the gl_compatibility per-pass omni budget at spawn.
const LIGHT_ON_DIST := 16.0
const LIGHT_OFF_DIST := 20.0
static var _player_cache: Node3D = null
## Frame-0 state (P0 round three): both gates start OFF.
## They used to start true, so all 31 braziers (62 particle
## emitters + 31 omni lights) burned on frame 0 and at Start
## until the first _process check culled them 0.05-0.41 s
## later — exactly the spike that blanks lit meshes on
## WebGL2. _ready applies the off state, then ONE deferred
## proximity check (below) turns on only the fires actually
## near the player before the first live frame.
var _near: bool = false
var _light_near: bool = not OS.has_feature("web")
var _check_left: float = 0.0

func _ready() -> void:
	add_to_group("brazier")
	var light := $Light as OmniLight3D
	light.omni_range = 6.5 * flame_scale
	light.position.y = 0.35 * flame_scale
	_configure_flame($Flame as CPUParticles3D)
	_configure_embers($Embers as CPUParticles3D)
	_check_left = 0.05 + float(get_instance_id() % 10) * 0.04
	_apply_lit()
	# The player is in the tree by the time deferred calls
	# run, so the near fires light before frame 0 renders —
	# distant ones never turn on at all.
	call_deferred("_check_proximity")

func _process(delta: float) -> void:
	_check_left -= delta
	if _check_left > 0.0:
		return
	_check_left = 0.35
	_check_proximity()

func _check_proximity() -> void:
	if not is_instance_valid(_player_cache):
		_player_cache = get_tree().get_first_node_in_group(
			"player") as Node3D
	if _player_cache == null:
		return
	var d := global_position.distance_to(_player_cache.global_position)
	var was := _near
	_near = d < EMIT_OFF_DIST if _near else d < EMIT_ON_DIST
	var was_light := _light_near
	if OS.has_feature("web"):
		_light_near = d < LIGHT_OFF_DIST if _light_near \
				else d < LIGHT_ON_DIST
	if _near != was or _light_near != was_light:
		_apply_lit()

func _apply_lit() -> void:
	var on := lit and _near
	($Flame as CPUParticles3D).emitting = on
	($Embers as CPUParticles3D).emitting = on
	($Light as OmniLight3D).visible = lit and _light_near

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
	# Amount cut 22 -> 8 (2026-12-01) plus the proximity
	# emission gate above: together they keep the full stage
	# under the WebGL render ceiling.
	p.amount = 8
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
	p.amount = 4  # 10 -> 4, same WebGL render-load cut as the flame.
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
