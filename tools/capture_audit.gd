extends SceneTree
## Debug-mode audit pass (2026-12-02, Kazuo: "inspect the game
## with debug mode and check all the parts that seem weird").
## Warps the knight through every debug-panel zone, takes the
## player-rig shot a player would actually see, plus free-cam
## shots for interiors and an overview. Enemies are frozen
## CONTINUOUSLY (ambush graves spawn fresh skeletons
## mid-capture otherwise) and input is locked before the
## first await so the title overlay never pauses the tree.
##   xvfb-run godot --path . --rendering-driver opengl3 \
##     --script res://tools/capture_audit.gd

var _stage: Node = null
var _p: Node = null
var _rig: Node = null
var _free: Camera3D = null

func _initialize() -> void:
	_run.call_deferred()

func _freeze() -> void:
	for e in get_nodes_in_group("enemies"):
		e.set_physics_process(false)
		e.set_process(false)

func _settle(frames: int) -> void:
	for i in frames:
		_freeze()
		_p.invuln_left = 999.0
		await physics_frame

func _shot(name: String) -> void:
	await process_frame
	await process_frame
	var img: Image = root.get_texture().get_image()
	img.save_png("res://playtest_shots/" + name + ".png")
	print("SHOT ", name, " ", img.get_size())

func _warp(pos: Vector3, yaw: float) -> void:
	_p.global_position = pos
	_p.velocity = Vector3.ZERO
	_p.fall_peak_y = pos.y
	_rig.yaw = yaw
	_rig.pitch = -0.16
	await _settle(45)

func _free_shot(name: String, pos: Vector3, look: Vector3) -> void:
	_free.global_position = pos
	_free.look_at(look, Vector3.UP)
	_free.current = true
	await _settle(6)
	await _shot(name)
	_rig.get_node("SpringArm3D/Shake/Camera3D").current = true

func _run() -> void:
	DirAccess.make_dir_recursive_absolute(
		ProjectSettings.globalize_path("res://playtest_shots"))
	_stage = load("res://src/world/stages/stage_01_graveyard.tscn").instantiate()
	root.add_child(_stage)
	_p = _stage.get_node("Player")
	_p.input_locked_for_test = true
	_p.lives = 99
	_rig = _p.get_node("CameraRig")
	_rig.get_node("SpringArm3D/Shake/Camera3D").current = true
	_free = Camera3D.new()
	_free.fov = 70.0
	_stage.add_child(_free)
	await _settle(30)

	await _warp(Vector3(-38, 0.6, 20), -0.81)
	await _shot("audit2_courtyard")
	await _warp(Vector3(-30, 3.0, -14), 0.15)
	await _shot("audit2_graves")
	await _warp(Vector3(5.5, 2.5, -13.5), -1.15)
	await _shot("audit2_bog")
	await _warp(Vector3(30, 6.2, -28), -0.5)
	await _shot("audit2_terrace")
	await _warp(Vector3(56, 9.4, -64.6), -0.48)
	await _shot("audit2_gorge")
	await _warp(Vector3(62, 10.6, -76), -0.48)
	await _shot("audit2_summit")

	# Interiors on the free camera (the rig collapses near walls).
	await _free_shot("audit2_catacombs", Vector3(30, 7.6, -55.5),
		Vector3(30, 6.4, -64))
	await _free_shot("audit2_hall_entry", Vector3(30, 7.4, -68.5),
		Vector3(30, 6.6, -58))
	await _free_shot("audit2_exit_chamber", Vector3(38, 8.2, -40),
		Vector3(45, 6.8, -48))
	await _free_shot("audit2_warden", Vector3(64, 12.4, -70),
		Vector3(72, 11.0, -77))
	# Top-down overview for seam / hole / stray-prop hunting.
	await _free_shot("audit2_overview", Vector3(15, 85, -35),
		Vector3(15, 0, -36))
	print("AUDIT CAPTURES DONE")
	quit()
