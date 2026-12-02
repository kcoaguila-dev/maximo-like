extends SceneTree
## Portal story captures (2026-12-02): the Maximo seal rule
## end to end — sealed while arena foes live (with the HUD
## prompt naming the seal), the flare the moment the last
## foe falls, and the open portal breathing with motes.
##   xvfb-run godot --path . --rendering-driver opengl3 \
##     --script res://tools/capture_portal.gd

var _stage: Node = null
var _p: Node = null

func _initialize() -> void:
	_run.call_deferred()

func _freeze() -> void:
	for e in get_nodes_in_group("enemies"):
		e.set_physics_process(false)
	_p.invuln_left = 999.0

func _frames(n: int) -> void:
	for i in n:
		_freeze()
		await physics_frame

func _snap(name: String) -> void:
	await process_frame
	await process_frame
	root.get_texture().get_image().save_png(
		"res://playtest_shots/" + name + ".png")
	print("SHOT ", name)

func _run() -> void:
	_stage = load("res://src/world/stages/stage_01_graveyard.tscn").instantiate()
	root.add_child(_stage)
	_p = _stage.get_node("Player")
	_p.input_locked_for_test = true
	_p.lives = 99
	var portal = _stage.get_node("ExitPortal")
	var cam := Camera3D.new()
	cam.fov = 70.0
	_stage.add_child(cam)
	# 1: Sealed, from the arena — dark ring, dim disc.
	_p.global_position = Vector3(62, 10.6, -76)
	_p.fall_peak_y = 10.6
	cam.global_position = Vector3(64.5, 12.2, -71.5)
	cam.look_at(Vector3(71, 10.8, -76), Vector3.UP)
	cam.current = true
	await _frames(40)
	await _snap("audit3_portal_sealed")
	# 2: Knight at the sealed portal — the prompt names the seal.
	# (Rig camera this time: the prompt is gameplay HUD.)
	_p.global_position = Vector3(68.2, 10.4, -76)
	_p.fall_peak_y = 10.4
	var rig = _p.get_node("CameraRig")
	rig.yaw = -1.57
	rig.pitch = -0.1
	rig.get_node("SpringArm3D/Shake/Camera3D").current = true
	await _frames(50)
	await _snap("audit3_portal_prompt")
	# 3+4: Kill the arena (Warden + guard) from the free cam:
	# catch the flare mid-surge, then the settled open portal.
	cam.current = true
	for e in portal.foes_in_radius():
		e.take_hit(9999, e.global_position + Vector3(1, 0, 0))
	for i in 18:
		await physics_frame
	await _snap("audit3_portal_flare")
	await _frames(90)
	await _snap("audit3_portal_open")
	print("PORTAL CAPTURES DONE — active=", portal.active)
	quit()
