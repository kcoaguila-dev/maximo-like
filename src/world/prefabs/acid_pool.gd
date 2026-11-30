extends Area3D
## Swamp acid: damages and throws the player back to their checkpoint
## (fair stakes: a hazard costs a tier, never progress-wiping).

func _ready() -> void:
	body_entered.connect(_on_body)
	_make_bubbles()

## Sparse glowing bubbles rising off the bog surface (visual only).
func _make_bubbles() -> void:
	var p := CPUParticles3D.new()
	p.amount = 42
	p.lifetime = 2.6
	p.preprocess = 2.6
	p.local_coords = false
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	p.emission_box_extents = Vector3(5.2, 0.05, 5.2)
	p.direction = Vector3(0, 1, 0)
	p.spread = 6.0
	p.gravity = Vector3(0, 0.12, 0)
	p.initial_velocity_min = 0.14
	p.initial_velocity_max = 0.3
	p.scale_amount_min = 0.5
	p.scale_amount_max = 1.1
	var grad := Gradient.new()
	grad.offsets = PackedFloat32Array([0.0, 0.25, 1.0])
	grad.colors = PackedColorArray([Color(0.45, 1, 0.5, 0),
			Color(0.45, 1, 0.5, 0.85), Color(0.45, 1, 0.5, 0)])
	p.color_ramp = grad
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_texture = load("res://assets/textures/moon_glow.png")
	var quad := QuadMesh.new()
	quad.size = Vector2(0.16, 0.16)
	quad.material = mat
	p.mesh = quad
	p.position.y = 0.12
	add_child(p)

func _on_body(body: Node) -> void:
	if body.is_in_group("enemies"):
		# Environmental kill: acid melts non-boss enemies instantly, and
		# the player is credited — a heavy launch into acid is a tactic.
		if not body.has_signal("boss_died") and not body.dead:
			if body.take_hit(999, global_position, {"heavy": true}):
				var ps: Array = get_tree().get_nodes_in_group("player")
				if ps.size() > 0:
					PlayerCombat.reward_kill(ps[0], body)
		return
	if not body.is_in_group("player"):
		return
	# No invulnerable mode exists anymore (pivot): acid always bites.
	body.take_damage(1, global_position)
	if not body.armor.is_dead():
		body.global_position = body.checkpoint_position
		body.velocity = Vector3.ZERO
