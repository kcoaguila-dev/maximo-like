extends SceneTree
## Compare DeckTile1/DeckRail1 local + global bases in the loaded stage
## against the literal tscn transform text.
## godot --headless --path . --script res://tools/probe_basis2.gd

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var stage = load("res://src/world/stages/stage_01_graveyard.tscn").instantiate()
	root.add_child(stage)
	await process_frame
	await process_frame
	for path in ["Zone6/Dressing/DeckTile1", "Zone6/Dressing/DeckRail1"]:
		var n: Node3D = stage.get_node(path)
		print("PROBE ", path)
		print("PROBE  local basis x=", n.transform.basis.x, " z=", n.transform.basis.z)
		print("PROBE  global basis x=", n.global_transform.basis.x, " z=", n.global_transform.basis.z)
		print("PROBE  rotation.y deg=", snappedf(rad_to_deg(n.rotation.y), 1),
			" global_rotation.y deg=", snappedf(rad_to_deg(n.global_rotation.y), 1))
	quit()
