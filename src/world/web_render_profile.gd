class_name WebRenderProfile
extends RefCounted
## Web-only render-load reductions (2026-12-01, WebGL P0
## second round). On a real GPU the full stage sits right at
## the compatibility renderer's ceiling: the title screen
## holds (tree paused, shadow maps cached, nothing skinned
## moving), but pressing PLAY tips it over — shadow passes
## re-render every frame, particles emit, enemies animate —
## and the viewport goes dark / flickers at the edge.
## Software rendering (SwiftShader) never reproduced that
## threshold, so the margin has to be structural, and it is
## web-only: the desktop build keeps its full look.
##
## One lever lives here (sun shadows off). The distance
## gating of the brazier omni lights lives in brazier_fire.gd
## next to the flame emission gate it mirrors.
##
## P0 round three (2026-12-02): do NOT touch
## root.scaling_3d_scale here. The 0.85 scale tried in round
## two splits the 3D/2D framebuffers in gl_compatibility
## (WebGL2/ANGLE) and adds a blit pass that can blank the
## opaque 3D pass on real GPUs — Brave on Windows rendered
## HUD + sky + the unshaded moon but NO lit meshes from the
## first frame after Start. Keep the scale at 1.0 on web.

static func apply(stage_root: Node) -> void:
	if not OS.has_feature("web"):
		return
	var sun := stage_root.get_node_or_null("Sun") \
			as DirectionalLight3D
	if sun != null:
		sun.shadow_enabled = false
	_trim_dressing(stage_root)
	# Deferred: apply() runs inside the terrain's _ready
	# cascade, where reading the player's global transform
	# can still race tree entry on web (a !is_inside_tree
	# console error, bisected 2026-12-02). One frame later
	# the stage is settled and the title still covers.
	Callable(WebRenderProfile, "_prewarm_shaders") \
			.call_deferred(stage_root)

## Draw-call trim (2026-12-02): small set-dressing props get
## a generous 52 m visibility range. Past that the fog
## (density 0.016) has eaten them anyway, and WebGL2 stops
## paying their draw calls — measured at spawn, the range
## takes the courtyard view from ~3,100 draws to ~2,240
## (-28%). Large structural pieces (any axis over 6 m —
## roof slabs, arch spans, terrain-scale work) are exempt
## so the stage silhouette can never pop.
static func _trim_dressing(stage_root: Node) -> void:
	var stack: Array = [stage_root]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		for c in n.get_children():
			stack.append(c)
		if not (n is MeshInstance3D):
			continue
		var mi := n as MeshInstance3D
		if mi.visibility_range_end != 0.0:
			continue
		if not "/Dressing/" in str(stage_root.get_path_to(mi)):
			continue
		var aabb: AABB = mi.global_transform * mi.get_aabb()
		var maxd: float = maxf(aabb.size.x,
			maxf(aabb.size.y, aabb.size.z))
		if maxd > 6.0:
			continue
		mi.visibility_range_end = 52.0
		mi.visibility_range_fade_mode = \
			GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED

## Shader pre-warm (2026-12-02): WebGL2 compiles a program
## the first time its material is DRAWN, and three programs
## first appear mid-gameplay — the slash arc (first swing),
## the bog mist (first bog approach) and the loot orb's
## unshaded emission material (first kill). One sub-visible
## (scale 0.001) instance of each is held in front of the
## spawn view for the first two frames, while the title
## screen covers the view, so the compiles happen behind
## the menu instead of hitching the first fight.
static func _prewarm_shaders(stage_root: Node) -> void:
	var player := stage_root.get_node_or_null("Player") \
			as Node3D
	if player == null:
		return
	var anchor: Vector3 = player.global_position \
			+ Vector3(0.0, 1.25, -1.6)
	var holder := Node3D.new()
	holder.name = "ShaderPrewarm"
	stage_root.add_child(holder)
	_warm_quad(holder, anchor + Vector3(-0.3, 0.0, 0.0),
			"res://assets/slash_arc.gdshader",
			{"arc_color": Color(0.65, 0.9, 1.0), "fade": 1.0})
	_warm_quad(holder, anchor + Vector3(0.3, 0.0, 0.0),
			"res://assets/bog_mist.gdshader",
			{"soft_tex": load(
				"res://assets/textures/flame_soft.png"),
			 "seed": 0.5, "alpha": 0.1})
	# The orb's own cached mesh + material, on a plain
	# instance: the program compiled is exactly LootOrb's,
	# and no placed-orb pickup logic ever runs.
	var orb := LootOrb.new()
	orb._build_visual()
	var orb_mi := MeshInstance3D.new()
	orb_mi.mesh = orb.mesh
	orb_mi.material_override = orb.material_override
	orb_mi.cast_shadow = \
		GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	holder.add_child(orb_mi)
	orb_mi.global_position = anchor + Vector3(0.0, -0.35, 0.0)
	orb_mi.scale = Vector3.ONE * 0.001
	orb.free()
	await stage_root.get_tree().process_frame
	await stage_root.get_tree().process_frame
	if is_instance_valid(holder):
		holder.queue_free()

static func _warm_quad(holder: Node3D, pos: Vector3,
		shader_path: String, params: Dictionary) -> void:
	var q := MeshInstance3D.new()
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE
	q.mesh = quad
	var m := ShaderMaterial.new()
	m.shader = load(shader_path)
	for k in params:
		m.set_shader_parameter(k, params[k])
	q.material_override = m
	q.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	holder.add_child(q)
	q.global_position = pos
	q.scale = Vector3.ONE * 0.001
