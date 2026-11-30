extends SceneTree
## Isolated front renders of KayKit dungeon doorway candidates, to pick
## a REAL open doorway model (wall_arched turned out to be a filled
## bricked-arch panel, 20/20 doorway-zone triangle coverage).
##   xvfb-run godot --path . --script res://tools/probe_models.gd

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://playtest_shots"))
	var world := Node3D.new()
	root.add_child(world)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50, -30, 0)
	sun.light_energy = 1.6
	world.add_child(sun)
	var we := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.12, 0.1, 0.22)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.7, 0.75, 0.9)
	env.ambient_light_energy = 0.9
	we.environment = env
	world.add_child(we)
	var floor_mi := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(60, 20)
	floor_mi.mesh = plane
	world.add_child(floor_mi)
	var models: Array = [
		["arched", "res://assets/packs/dungeon/wall_arched.gltf.glb"],
		["doorway_sides", "res://assets/packs/dungeon/wall_doorway_sides.gltf.glb"],
		["doorway", "res://assets/packs/dungeon/wall_doorway.glb"],
		["doorway_Tsplit", "res://assets/packs/dungeon/wall_doorway_Tsplit.gltf.glb"],
	]
	var x := -16.5
	for entry in models:
		var mi: Node3D = load(entry[1]).instantiate()
		mi.position = Vector3(x, 0, 0)
		world.add_child(mi)
		var label := Label3D.new()
		label.text = entry[0]
		label.pixel_size = 0.01
		label.position = Vector3(x, 4.8, 0)
		world.add_child(label)
		x += 11.0
	var cam := Camera3D.new()
	cam.fov = 55.0
	world.add_child(cam)
	cam.global_position = Vector3(0, 2.6, 13)
	cam.look_at(Vector3(0, 1.8, 0), Vector3.UP)
	cam.current = true
	for i in 15:
		await process_frame
	var img: Image = root.get_texture().get_image()
	img.save_png("res://playtest_shots/probe_models.png")
	print("SHOT probe_models")
	quit(0)
