extends SceneTree
## Temp capture: the dressed Exit Portal, dormant and active,
## from the Warden arena — the angle the player reads it from.
##   xvfb-run godot --path . --rendering-driver opengl3 \
##     --script res://tools/capture_portal.gd

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var stage = load("res://src/world/stages/stage_01_graveyard.tscn").instantiate()
	root.add_child(stage)
	var p = stage.get_node("Player")
	p.input_locked_for_test = true
	p.lives = 99
	p.global_position = Vector3(62, 10.6, -76)
	p.fall_peak_y = 10.6
	var cam := Camera3D.new()
	cam.fov = 70.0
	stage.add_child(cam)
	cam.global_position = Vector3(64.5, 12.2, -71.5)
	cam.look_at(Vector3(71, 10.8, -76), Vector3.UP)
	cam.current = true
	for i in 40:
		for e in get_nodes_in_group("enemies"):
			e.set_physics_process(false)
		p.invuln_left = 999.0
		await physics_frame
	await process_frame
	await process_frame
	root.get_texture().get_image().save_png(
		"res://playtest_shots/audit2_portal_dormant.png")
	print("SHOT dormant")
	stage.get_node("ExitPortal").activate()
	for i in 10:
		await physics_frame
	await process_frame
	await process_frame
	root.get_texture().get_image().save_png(
		"res://playtest_shots/audit2_portal_active.png")
	print("SHOT active")
	quit()
