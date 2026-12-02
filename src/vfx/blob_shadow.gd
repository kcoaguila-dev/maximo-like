class_name BlobShadow
extends Node3D
## PS2-style blob shadow: a downward raycast pins a soft dark disc to the
## floor beneath the entity, so jumps and plunges are easy to judge.
## Visual only; the disc shrinks as the entity rises and hides over voids.

const RAY_LEN: float = 12.0
## Perf (2026-12-02): enemy blobs farther than this from the
## player are sub-pixel smudges — hide and skip the raycast.
const SLEEP_DIST: float = 36.0
var _ray: RayCast3D
var _disc: MeshInstance3D
var _ring: MeshInstance3D
var _ring_mat: StandardMaterial3D
var _last_owner_pos: Vector3 = Vector3.ZERO
var _has_last: bool = false
var _owner_checked: bool = false
var _owner_is_enemy: bool = false
var _player: Node3D = null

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
	# Landing ring (Phase B): while the owner is airborne the ring
	# rings the blob, tightening and brightening with height — and
	# burning amber on a plunge — so the landing spot reads early.
	_ring_mat = StandardMaterial3D.new()
	_ring_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_ring_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_ring_mat.albedo_color = Color(0.9, 0.95, 1.0, 0.0)
	var tor := TorusMesh.new()
	tor.inner_radius = 0.44
	tor.outer_radius = 0.54
	tor.rings = 24
	_ring = MeshInstance3D.new()
	_ring.mesh = tor
	_ring.material_override = _ring_mat
	_ring.top_level = true
	_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_ring.visible = false
	add_child(_ring)

func _process(_delta: float) -> void:
	if _ray == null or _disc == null:
		return
	var owner_node: Node = get_parent()
	if not _owner_checked:
		_owner_checked = true
		_owner_is_enemy = owner_node != null \
			and owner_node.is_in_group("enemies")
	var owner_pos: Vector3 = (owner_node as Node3D).global_position \
		if owner_node is Node3D else global_position
	# Distance sleep: a far-off enemy's blob is invisible in
	# practice; hide it and skip the raycast entirely. (The
	# player's own blob never sleeps.)
	if _owner_is_enemy:
		if _player == null or not is_instance_valid(_player):
			_player = get_tree().get_first_node_in_group("player") \
				as Node3D
		if _player != null and owner_pos.distance_to(
				_player.global_position) > SLEEP_DIST:
			_disc.visible = false
			_ring.visible = false
			_last_owner_pos = owner_pos
			_has_last = true
			return
	# Idle skip: a grounded owner that has not moved since
	# the last cast is standing on the same floor patch — the
	# disc is already exactly where the ray would put it.
	var body := owner_node as CharacterBody3D
	if body != null and body.is_on_floor() and _disc.visible \
			and _has_last and owner_pos.distance_squared_to(
				_last_owner_pos) < 0.0004:
		return
	_ray.force_raycast_update()
	_last_owner_pos = owner_pos
	_has_last = true
	if _ray.is_colliding():
		var hit: Vector3 = _ray.get_collision_point()
		_disc.visible = true
		_disc.global_position = hit + Vector3(0, 0.025, 0)
		var height: float = global_position.distance_to(hit)
		var s: float = clampf(1.0 - height * 0.08, 0.35, 1.0)
		_disc.scale = Vector3(s, 1.0, s)
		_update_ring(hit, height, s)
	else:
		_disc.visible = false
		_ring.visible = false

func _update_ring(hit: Vector3, height: float, disc_scale: float) -> void:
	var owner_node: Node = get_parent()
	var airborne: bool = false
	var plunging: bool = false
	if owner_node is CharacterBody3D:
		airborne = not (owner_node as CharacterBody3D).is_on_floor()
	var fsm = owner_node.get("fsm") if owner_node else null
	if fsm != null and fsm.get("current_name") == "plunge":
		plunging = true
		airborne = true
	if not airborne:
		_ring.visible = false
		return
	var hf: float = clampf(height / 6.0, 0.0, 1.0)
	_ring.visible = true
	_ring.global_position = hit + Vector3(0, 0.03, 0)
	# Tightens as the fall grows: the ring closes on the landing.
	var rs: float = disc_scale * lerpf(1.3, 0.8, hf) * (0.85 if plunging else 1.0)
	_ring.scale = Vector3(rs, 1.0, rs)
	if plunging:
		_ring_mat.albedo_color = Color(1.0, 0.68, 0.28, 0.85)
	else:
		_ring_mat.albedo_color = Color(0.9, 0.95, 1.0, 0.30 + 0.40 * hf)
