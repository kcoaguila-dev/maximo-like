extends SceneTree
## One-off context shots (2026-12-02): the whole path from the
## crypt door to the bridge gauntlet, wide angles.
##   xvfb-run godot --path . --rendering-driver opengl3 \
##     --script res://tools/capture_path.gd

var _stage: Node = null
var _p: Node = null
var _cam: Camera3D = null

func _initialize() -> void:
	_run.call_deferred()

func _freeze() -> void:
	for e in get_nodes_in_group("enemies"):
		e.set_physics_process(false)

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
	_p.lives = 3
	_p.get_node("CameraRig").set_process(false)
	_stage.get_node("Zone6/RollingBell").set_physics_process(false)
	_cam = Camera3D.new()
	_cam.fov = 70.0
	_stage.add_child(_cam)
	# A: From above the crypt's shoulder, the whole route
	# unrolls: door -> causeway -> S2 -> ferries -> S3 -> arena.
	_p.global_position = Vector3(50.6, 6.9, -57.5)
	_p.fall_peak_y = 6.9
	_p.velocity = Vector3.ZERO
	_p.rotation.y = -0.81
	_cam.global_position = Vector3(43.5, 15.5, -47.5)
	_cam.look_at(Vector3(58.0, 8.5, -70.0), Vector3.UP)
	_cam.current = true
	await _frames(40)
	await _snap("fix_path_wide")
	# B: From over the gorge, looking back at the door and the
	# causeway with the decks climbing behind the knight.
	_p.global_position = Vector3(52.2, 8.1, -59.3)
	_p.fall_peak_y = 8.1
	_p.rotation.y = 2.33
	_cam.global_position = Vector3(63.0, 12.5, -50.5)
	_cam.look_at(Vector3(50.0, 6.8, -57.5), Vector3.UP)
	await _frames(40)
	await _snap("fix_path_gorge")
	print("PATH CAPTURES DONE")
	quit()
