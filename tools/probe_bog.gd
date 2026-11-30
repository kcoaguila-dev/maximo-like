extends SceneTree
## What does the bog floor raycast at (-7, -22) actually hit?
## godot --headless --path . --script res://tools/probe_bog.gd

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var stage = load("res://src/world/stages/stage_01_graveyard.tscn").instantiate()
	root.add_child(stage)
	await physics_frame
	await physics_frame
	var space = root.get_world_3d().direct_space_state
	for pt in [Vector2(-7, -22), Vector2(-4, -20), Vector2(-2, -24)]:
		var q = PhysicsRayQueryParameters3D.create(
			Vector3(pt.x, 16, pt.y), Vector3(pt.x, -8, pt.y))
		var hit = space.intersect_ray(q)
		if hit.is_empty():
			print("PROBE ", pt, " -> no hit")
		else:
			var col = hit["collider"]
			print("PROBE ", pt, " -> y=", snappedf(hit["position"].y, 0.01),
				" collider=", col.name, " (", col.get_parent().name, ")")
	quit()
