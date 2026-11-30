extends SceneTree
## Debug: why did the zone-3 bog spitter stop firing after the LOS
## gate? Replicates tests/run_stage1.gd's spitter segment exactly.
func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var stage: Node = load("res://src/world/stages/stage_01_graveyard.tscn").instantiate()
	root.add_child(stage)
	var p = stage.get_node("Player")
	p.input_locked_for_test = true
	for i in 30:
		await physics_frame
	var spitter: Node = null
	var stack: Array = [stage.get_node("Zone3")]
	while not stack.is_empty():
		var cur: Node = stack.pop_back()
		if cur.name.begins_with("Spitter"):
			spitter = cur
		for c in cur.get_children():
			stack.append(c)
	print("spitter at ", spitter.global_position)
	p.global_position = spitter.global_position + Vector3(5, 0.5, 0)
	for i in 10:
		await physics_frame
	print("player at ", p.global_position, " on_floor=", p.is_on_floor())
	var from: Vector3 = spitter.global_position + Vector3(0, 1.6, 0)
	var to: Vector3 = p.global_position + Vector3(0, 0.8, 0)
	var q := PhysicsRayQueryParameters3D.create(from, to)
	q.exclude = [spitter.get_rid()]
	var hit: Dictionary = root.world_3d.direct_space_state.intersect_ray(q)
	if hit.is_empty():
		print("LOS ray: EMPTY (clear)")
	else:
		print("LOS ray hit: ", (hit["collider"] as Node).name, " (", (hit["collider"] as Node).get_class(), ") at ", hit["position"], " is_player=", hit["collider"] == p)
	print("has_los() = ", spitter._has_los())
	# Walk the arc segment by segment and name every hit.
	var ft: float = 1.15
	var disp: Vector3 = to - from
	var vel := Vector3(disp.x / ft, (disp.y + 0.5 * 22.0 * ft * ft) / ft, disp.z / ft)
	print("arc vel = ", vel)
	var prev: Vector3 = from
	for i in range(1, 9):
		var t: float = ft * float(i) / 8.0
		var pt: Vector3 = from + vel * t + Vector3(0, -11.0, 0) * t * t
		var q2 := PhysicsRayQueryParameters3D.create(prev, pt)
		q2.exclude = [spitter.get_rid()]
		var h2: Dictionary = root.world_3d.direct_space_state.intersect_ray(q2)
		if h2.is_empty():
			print(" seg ", i, " clear -> ", pt)
		else:
			print(" seg ", i, " HIT ", (h2["collider"] as Node).name, " at ", h2["position"], " segto ", pt)
		prev = pt
	quit(0)
