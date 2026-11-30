extends SceneTree
## Verification shots for the final cleanup pass: (1) courtyard shrine
## + 0.85x Knight, (2) bog: Mage spitter + swirling acid + gnarled tree.
##   xvfb-run godot --path . --script res://tools/capture_final4.gd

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
	for i in 40:
		await physics_frame
	# 1: Knight beside the courtyard shrine (player stands 2.5 m SE of
	# it, camera frames both).
	var shrines: Array = stage.find_children("Shrine*", "", true, false)
	var s0: Vector3 = (shrines[0] as Node3D).global_position
	p.global_position = s0 + Vector3(-1.7, 0.3, 1.1)
	p.get_node("BodyPivot").rotation.y = -0.7
	await view(s0 + Vector3(-4.4, 2.1, 4.8), s0 + Vector3(0, 1.2, 0))
	await shot("final_shrine")
	# 2: Bog from above the SE rim: Mage spitter on the near shore,
	# the swirling disc below, decorated tree on the far shore.
	await view(Vector3(12.5, 6.5, -5), Vector3(-4, -1.2, -19))
	await shot("final_bog")
	# 2b: Mage close-up: hat, green eyes, staff + gem.
	var sp: Node3D = null
	for e in get_nodes_in_group("enemies"):
		if e.name.begins_with("Spitter"):
			sp = e
	if sp != null:
		var c: Vector3 = sp.global_position
		await view(c + Vector3(2.0, 1.7, 2.4), c + Vector3(0, 1.35, 0))
		await shot("final_mage")
	quit(0)
