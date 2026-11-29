class_name BlobShadow
extends Node3D
## PS2-style blob shadow: a downward raycast pins a soft dark disc to the
## floor beneath the entity, so jumps and plunges are easy to judge.
## Visual only; the disc shrinks as the entity rises and hides over voids.

const RAY_LEN: float = 12.0
var _ray: RayCast3D
var _disc: MeshInstance3D

func _ready() -> void:
	_ray = RayCast3D.new()
	_ray.target_position = Vector3(0, -RAY_LEN, 0)
	_ray.position = Vector3(0, 0.25, 0)
	add_child(_ray)
	var owner_body := get_parent() as PhysicsBody3D
	if owner_body:
		_ray.add_exception_rid(owner_body.get_rid())
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(0, 0, 0, 0.55)
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.5
	cyl.bottom_radius = 0.5
	cyl.height = 0.02
	cyl.radial_segments = 24
	_disc = MeshInstance3D.new()
	_disc.mesh = cyl
	_disc.material_override = mat
	_disc.top_level = true
	_disc.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_disc)

func _process(_delta: float) -> void:
	if _ray == null or _disc == null:
		return
	_ray.force_raycast_update()
	if _ray.is_colliding():
		var hit: Vector3 = _ray.get_collision_point()
		_disc.visible = true
		_disc.global_position = hit + Vector3(0, 0.025, 0)
		var s: float = clampf(1.0 - global_position.distance_to(hit) * 0.08, 0.35, 1.0)
		_disc.scale = Vector3(s, 1.0, s)
	else:
		_disc.visible = false
