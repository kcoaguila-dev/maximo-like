extends SceneTree
## UI verification: live HUD, gothic pause menu, settings panel.
## The player is NOT input-locked here, so the menu overlay activates
## (title first, dismissed programmatically).
##   xvfb-run godot --path . --script res://tools/capture_ui.gd

func _initialize() -> void:
	_run.call_deferred()

func shot(name: String) -> void:
	await process_frame
	await process_frame
	await process_frame
	var img: Image = root.get_texture().get_image()
	img.save_png("res://playtest_shots/" + name + ".png")
	print("SHOT ", name)

func _run() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://playtest_shots"))
	var stage: Node = load("res://src/world/stages/stage_01_graveyard.tscn").instantiate()
	root.add_child(stage)
	for e in get_nodes_in_group("enemies"):
		e.set_physics_process(false)
	var overlay = stage.get_node("MenuOverlay")
	for i in 30:
		await process_frame
	overlay._on_play()
	for i in 50:
		await process_frame
	await shot("ui_hud")
	overlay.toggle_pause()
	await shot("ui_pause")
	overlay._open_settings(false)
	await shot("ui_settings")
	quit(0)
