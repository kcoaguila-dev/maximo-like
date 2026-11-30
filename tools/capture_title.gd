extends SceneTree
## Title screen shot: stage loaded unlocked so the menu overlay
## shows the title (centered 320 px buttons) over the live scene.
##   xvfb-run godot --path . --script res://tools/capture_title.gd

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://playtest_shots"))
	var stage: Node = load("res://src/world/stages/stage_01_graveyard.tscn").instantiate()
	root.add_child(stage)
	for e in get_nodes_in_group("enemies"):
		e.set_physics_process(false)
	for i in 45:
		await process_frame
	var img: Image = root.get_texture().get_image()
	img.save_png("res://playtest_shots/ui_title.png")
	print("SHOT ui_title")
	quit(0)
