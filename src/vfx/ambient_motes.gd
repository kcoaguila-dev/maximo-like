class_name AmbientMotes
extends Node3D
## Drifting dust/firefly motes around the player (MultiMesh, 24
## instances, billboarded unshaded quads — cheap and WebGL2-safe) so
## the moonlit air feels alive. Positions are player-relative with a
## slow sine drift; two tints alternate pale blue / gold.

const COUNT: int = 24
const SPREAD: float = 15.0

var _mm: MultiMesh
var _seeds: Array = []
var _player = null
var _t: float = 0.0

func _ready() -> void:
	var quad := QuadMesh.new()
	quad.size = Vector2(0.07, 0.07)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(1, 1, 1, 0.7)
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	quad.material = mat
	_mm = MultiMesh.new()
	_mm.transform_format = MultiMesh.TRANSFORM_3D
	_mm.use_colors = true
	_mm.mesh = quad
	_mm.instance_count = COUNT
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = _mm
	add_child(mmi)
	var rng := RandomNumberGenerator.new()
	rng.seed = 4242
	for i in COUNT:
		_seeds.append(Vector4(rng.randf_range(-SPREAD, SPREAD), rng.randf_range(0.2, 3.4), rng.randf_range(-SPREAD, SPREAD), rng.randf_range(0.5, 1.5)))
		_mm.set_instance_color(i, Color(1.0, 0.85, 0.45, 0.8) if i % 3 == 0 else Color(0.72, 0.84, 1.0, 0.7))
	var ps: Array = get_tree().get_nodes_in_group("player")
	if ps.size() > 0:
		_player = ps[0]

func _process(delta: float) -> void:
	if _player == null or not is_instance_valid(_player):
		return
	_t += delta
	var base: Vector3 = _player.global_position
	for i in COUNT:
		var s: Vector4 = _seeds[i]
		var pos: Vector3 = base + Vector3(
			s.x + sin(_t * 0.11 * s.w + float(i)) * 1.6,
			s.y + sin(_t * 0.23 * s.w + float(i) * 1.7) * 0.5,
			s.z + cos(_t * 0.09 * s.w + float(i) * 0.6) * 1.6)
		_mm.set_instance_transform(i, Transform3D(Basis(), pos))
