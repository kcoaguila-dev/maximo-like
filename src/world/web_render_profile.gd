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
