extends SceneTree
## Stage 1 v2 (KayKit clean-slate) verification captures: 3 heroic rig
## shots (tuned camera, no overrides) + 1 top-down overview checked
## against the v2 map's organic S-curve.
## Run under a virtual display:
##   xvfb-run godot --path . --script res://tools/capture_stage01_v3.gd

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
	# Verification stills: freeze the roster at its posts so enemies do
	# not converge on the idle player and photobomb the vistas.
	for e in get_nodes_in_group("enemies"):
		e.set_physics_process(false)
	p.get_node("CameraRig/SpringArm3D/Shake/Camera3D").current = true
	var rig = p.get_node("CameraRig")
	# 1: Crypt Courtyard spawn vista — mausoleum, particle braziers,
	# cobble plaza, iron fence, summit silhouette down the NE sightline.
	rig.yaw = -0.81
	for i in 25:
		await physics_frame
	await shot("v3_01_courtyard")
	# 2: Rolling Meadow bowl — boulders, springboard, chest overlook.
	await settle(p, Vector3(-20, 5.4, -20), rig, 0.15)
	await shot("v3_02_meadow")
	# 3: Acid Causeway — pools + stepping stones, terraces beyond.
	await settle(p, Vector3(-16, 3.4, -17), rig, -1.15)
	await shot("v3_03_causeway")
	# 3b: Belfry Gauntlet — from bridge deck S1: rolling-bell lane, decks
	# stepping up to the summit arena and the three-tier belfry tower.
	await settle(p, Vector3(56, 9.6, -64.6), rig, -0.48)
	await shot("v3_05_summit")
	# 4: Top-down overview (map check) with a free camera. Verification
	# lighting only: hide the moon disc, kill fog, lift ambient.
	var moon = stage.get_node_or_null("Moon")
	if moon:
		moon.visible = false
	var halo = stage.get_node_or_null("MoonHalo")
	if halo:
		halo.visible = false
	var env = stage.get_node("WorldEnvironment").environment
	env.fog_enabled = false
	env.ambient_light_energy = 1.2
	var cam := Camera3D.new()
	cam.fov = 60.0
	cam.far = 500.0
	stage.add_child(cam)
	cam.global_position = Vector3(7, 125, -36)
	cam.rotation_degrees = Vector3(-90, 0, 0)
	cam.current = true
	await shot("v3_04_overview")
	quit(0)
