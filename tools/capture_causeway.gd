extends SceneTree
## Causeway + summit-spacing captures (2026-12-02): the crypt
## exit after the S1 deck was replaced by the stone causeway,
## and the summit landing after the Warden moved off it.
## Free camera at eye level (deterministic framing); the rig's
## process is frozen so its hero-fade cannot hide the knight.
##   xvfb-run godot --path . --rendering-driver opengl3 \
##     --script res://tools/capture_causeway.gd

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

func _place(pos: Vector3, face_yaw: float) -> void:
	_p.global_position = pos
	_p.fall_peak_y = pos.y
	_p.velocity = Vector3.ZERO
	_p.rotation.y = face_yaw

func _view(cam_pos: Vector3, target: Vector3) -> void:
	_cam.global_position = cam_pos
	_cam.look_at(target, Vector3.UP)
	_cam.current = true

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
	# 1: Inside the crypt exit, through the arch — the causeway
	# foot and open sky where the deck corner used to hang.
	_place(Vector3(46.4, 6.05, -54.9), -PI / 2)
	_view(Vector3(43.8, 7.2, -54.8), Vector3(50.5, 6.3, -56.6))
	await _frames(40)
	await _snap("fix_chamber_exit")
	# 2: On the causeway, looking up the climb to S2.
	_place(Vector3(53.1, 8.5, -59.9), -0.81)
	_view(Vector3(51.1, 8.9, -58.0), Vector3(54.4, 9.2, -61.2))
	await _frames(40)
	await _snap("fix_causeway_climb")
	# 3: Top of the causeway, looking back down at the castle door.
	_place(Vector3(52.9, 8.55, -59.9), 2.33)
	_view(Vector3(54.8, 10.6, -60.0), Vector3(48.8, 6.6, -55.9))
	await _frames(40)
	await _snap("fix_causeway_lookback")
	# 4: Summit landing — shrine clear, the Warden across the
	# arena on the portal approach.
	_place(Vector3(59.0, 9.85, -72.0), -0.75)
	_view(Vector3(54.0, 13.0, -67.0), Vector3(67.5, 10.0, -80.5))
	await _frames(40)
	await _snap("fix_summit_landing")
	print("CAUSEWAY CAPTURES DONE")
	quit()
