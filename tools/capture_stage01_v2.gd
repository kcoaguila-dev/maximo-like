extends SceneTree
## Stage 1 v2 verification captures: 3 heroic rig shots (tuned camera,
## no overrides) + 1 top-down overview to compare against the v2 map.

func _initialize() -> void:
	_run.call_deferred()

func shot(name: String) -> void:
	await process_frame
	await process_frame
	var img: Image = root.get_texture().get_image()
	img.save_png("res://playtest_shots/" + name + ".png")
	print("SHOT ", name, " ", img.get_size())

func settle(p: Node3D, pos: Vector3, rig: Node, yaw: float, frames: int = 50) -> void:
	p.global_position = pos
	p.velocity = Vector3.ZERO
	rig.yaw = yaw
	for i in frames:
		await physics_frame

func _run() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://playtest_shots"))
	var stage: Node = load("res://src/world/stages/stage_01_graveyard.tscn").instantiate()
	root.add_child(stage)
	var p = stage.get_node("Player")
	p.input_locked_for_test = true
	p.get_node("CameraRig/SpringArm3D/Shake/Camera3D").current = true
	var rig = p.get_node("CameraRig")
	# 1: Crypt Courtyard spawn vista (player at spawn, facing the path east).
	rig.yaw = -PI / 2.0
	for i in 60:
		await physics_frame
	await shot("v2_01_courtyard")
	# 2: Rolling Meadow — looking NW over the bowl: boulders, springboard.
	await settle(p, Vector3(31, 3.4, 0), rig, PI / 4.0)
	await shot("v2_02_meadow")
	# 3: Acid Causeway — from the meadow rim: bog, branch, terraces.
	await settle(p, Vector3(13.5, 1.4, -20.5), rig, 0.0)
	await shot("v2_03_causeway")
	# 4: Top-down overview (map check) with a free camera. Verification
	# lighting only: hide the moon disc, kill fog, lift ambient.
	stage.get_node("Moon").visible = false
	var env = stage.get_node("WorldEnvironment").environment
	env.fog_enabled = false
	env.ambient_light_energy = 1.2
	var cam := Camera3D.new()
	cam.fov = 60.0
	cam.far = 400.0
	stage.add_child(cam)
	cam.global_position = Vector3(22, 108, -41)
	cam.rotation_degrees = Vector3(-90, 0, 0)
	cam.current = true
	await shot("v2_04_overview")
	quit(0)
