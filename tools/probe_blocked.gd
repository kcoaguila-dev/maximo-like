extends SceneTree
## Probe for Kazuo's 2026-11-30 "its blocked" screenshot: captures the
## SealedGate front and the catacombs facade front, and raycasts the
## critical-path doorways at chest height to see which are physically
## open. Run:
##   xvfb-run godot --path . --script res://tools/probe_blocked.gd

func shot(name: String) -> void:
	await process_frame
	await process_frame
	var img: Image = root.get_texture().get_image()
	img.save_png("res://playtest_shots/" + name + ".png")
	print("SHOT ", name)

func fly_to(cam: Camera3D, pos: Vector3, target: Vector3) -> void:
	cam.global_position = pos
	cam.look_at(target, Vector3.UP)
	for i in 12:
		await physics_frame

func ray(label: String, from: Vector3, to: Vector3) -> void:
	var q := PhysicsRayQueryParameters3D.create(from, to)
	q.collide_with_areas = false
	var hit: Dictionary = root.world_3d.direct_space_state.intersect_ray(q)
	if hit.is_empty():
		print("RAY ", label, " CLEAR ", from, " -> ", to)
	else:
		var col = hit.get("collider")
		print("RAY ", label, " HIT ", (col as Node).name if col else "?",
			" at ", hit.get("position"), " from ", from)

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://playtest_shots"))
	var stage: Node = load("res://src/world/stages/stage_01_graveyard.tscn").instantiate()
	root.add_child(stage)
	var p = stage.get_node("Player")
	p.input_locked_for_test = true
	for e in get_nodes_in_group("enemies"):
		e.set_physics_process(false)
	# Park the player far away so it never photobombs or trips prompts.
	p.global_position = Vector3(-60, 12, 30)
	for i in 15:
		await physics_frame
	var cam := Camera3D.new()
	cam.fov = 62.0
	cam.far = 400.0
	stage.add_child(cam)
	cam.current = true
	# A: SealedGate from the north (player approach side).
	await fly_to(cam, Vector3(30, 9.0, -25.5), Vector3(30, 6.5, -36))
	await shot("probe_gate_front")
	# B: Catacombs facade from the north.
	await fly_to(cam, Vector3(30, 10.0, -31.5), Vector3(30, 7.5, -41))
	await shot("probe_facade_front")
	# C: Facade straight-on, wide, from higher up (reads every segment).
	await fly_to(cam, Vector3(30, 11.5, -28), Vector3(30, 7.0, -40))
	await shot("probe_facade_wide")
	# D: Inside the hall, looking north at the south door - door
	# torches + ceiling must read (Kazuo: "i cant see wheres the
	# door", and the sky showed through the single-sided roof).
	await fly_to(cam, Vector3(30, 8.2, -64), Vector3(30, 7.2, -53))
	await shot("probe_hall_interior")
	# Physics: chest-height rays through every facade segment centre.
	for x in [18.0, 22.0, 26.0, 30.0, 34.0, 38.0, 42.0]:
		await ray("facade x=%d" % int(x), Vector3(x, 7.2, -36), Vector3(x, 7.2, -44))
	# Sealed gate approach ray (gate locked by default in this load).
	await ray("sealed_gate", Vector3(30, 7.2, -29), Vector3(30, 7.2, -39))
	# Hall doorways (D segments) inside zone 5.
	await ray("hall_south_D30", Vector3(30, 7.2, -50), Vector3(30, 7.2, -58))
	await ray("hall_west_D-60", Vector3(16, 7.2, -60), Vector3(24, 7.2, -60))
	await ray("exit_arch", Vector3(45, 7.2, -56), Vector3(53, 7.2, -56))
	quit(0)
