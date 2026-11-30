extends SceneTree
## Diagnostic free-camera close-ups for the visual polish pass (before/
## after evidence): bridge decks top-down + eye level, meadow boulder +
## springboard, bog stones, warden, crow, hero.
##   xvfb-run godot --path . --script res://tools/capture_diag.gd

var _cam: Camera3D

func _initialize() -> void:
	_run.call_deferred()

func shot(name: String) -> void:
	await process_frame
	await process_frame
	var img: Image = root.get_texture().get_image()
	img.save_png("res://playtest_shots/" + name + ".png")
	print("SHOT ", name)

func view(pos: Vector3, target: Vector3) -> void:
	_cam.global_position = pos
	_cam.look_at(target, Vector3.UP)
	await process_frame

func _run() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://playtest_shots"))
	var stage: Node = load("res://src/world/stages/stage_01_graveyard.tscn").instantiate()
	root.add_child(stage)
	var p = stage.get_node("Player")
	p.input_locked_for_test = true
	for e in get_nodes_in_group("enemies"):
		e.set_physics_process(false)
	_cam = Camera3D.new()
	_cam.fov = 55.0
	_cam.far = 600.0
	stage.add_child(_cam)
	_cam.current = true
	for i in 30:
		await physics_frame
	# Bridge: top-down over all three decks, then eye-level along S1.
	await view(Vector3(56, 26, -66), Vector3(56, 8, -66.01))
	await shot("diag_bridge_top")
	await view(Vector3(49.5, 9.6, -53.5), Vector3(58, 9.0, -68))
	await shot("diag_bridge_eye")
	# Meadow: springboard + overlook from the bowl; boulder row.
	await view(Vector3(-26, 4.6, -19), Vector3(-18.5, 4.4, -27))
	await shot("diag_meadow_spring")
	await view(Vector3(-29, 4.2, -13), Vector3(-35, 2.6, -7))
	await shot("diag_meadow_boulder")
	# Bog: stepping stones + pools from the south shore.
	await view(Vector3(-5, 2.2, -11.5), Vector3(-6, -1.2, -22))
	await shot("diag_bog")
	# Warden on the summit.
	await view(Vector3(57.5, 12.6, -69.5), Vector3(62, 11.6, -74.5))
	await shot("diag_warden")
	# Hero front close-up (player at the courtyard, camera in front).
	p.global_position = Vector3(-34, 1.2, 16)
	p.get_node("BodyPivot").rotation.y = 2.6
	p.armor.tier = 1  # BOXERS/Ember: charcoal tint + pulsing core shot
	p._refresh_visual()
	p.get_node("HeroAnim")._apply_tier()
	for i in 20:
		await physics_frame
	await view(Vector3(-35.8, 2.1, 18.9), Vector3(-34, 1.7, 16))
	await shot("diag_hero")
	quit(0)
