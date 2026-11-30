extends SceneTree
## Engine audit: DeckRail / DeckTile global positions in the built
## scene, with each rail's lateral offset from the tile-row line of
## its deck (deck = group of tiles sharing a yaw).
## godot --headless --path . --script res://tools/probe_rails.gd

func _initialize() -> void:
	_run.call_deferred()

func _collect(n: Node, rails: Array, tiles: Array) -> void:
	if n.name.begins_with("DeckRail"):
		rails.append(n)
	if n.name.begins_with("DeckTile"):
		tiles.append(n)
	for c in n.get_children():
		_collect(c, rails, tiles)

func _run() -> void:
	var stage = load("res://src/world/stages/stage_01_graveyard.tscn").instantiate()
	root.add_child(stage)
	await physics_frame
	await physics_frame
	var rails: Array = []
	var tiles: Array = []
	_collect(stage, rails, tiles)
	print("PROBE tiles=", tiles.size(), " rails=", rails.size())
	for t in tiles:
		var tp: Vector3 = t.global_position
		print("PROBE tile (", snappedf(tp.x, 0.01), ", ", snappedf(tp.z, 0.01), ") yaw=", snappedf(rad_to_deg(t.global_rotation.y), 1))
	for r in rails:
		var rp: Vector3 = r.global_position
		var xa: Vector3 = r.global_transform.basis.x.normalized()
		print("PROBE rail (", snappedf(rp.x, 0.01), ", ", snappedf(rp.z, 0.01), ") xaxis=(", snappedf(xa.x, 0.01), ", ", snappedf(xa.z, 0.01), ")")
	quit()
