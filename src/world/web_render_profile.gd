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
## Two of the three levers live here (sun shadows off,
## internal 3D render scale 0.85 — the HUD/canvas stays at
## full resolution). The third, distance-gating the brazier
## omni lights, lives in brazier_fire.gd next to the flame
## emission gate it mirrors.

static func apply(stage_root: Node) -> void:
	if not OS.has_feature("web"):
		return
	var sun := stage_root.get_node_or_null("Sun") \
			as DirectionalLight3D
	if sun != null:
		sun.shadow_enabled = false
	stage_root.get_tree().root.scaling_3d_scale = 0.85
