extends SceneTree
## Draw-call probe (2026-12-02 smoothness pass): loads the
## stage, dismisses the title, settles at the spawn view and
## reports Performance draw-call monitors, plus a census of
## batchable Dressing mesh instances per zone.
##   xvfb-run godot --path . --rendering-driver opengl3 \
##     --script res://tools/probe_draws.gd

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var stage: Node = load(
		"res://src/world/stages/stage_01_graveyard.tscn"
		).instantiate()
	root.add_child(stage)
	await process_frame
	await process_frame
	var menu = stage.get_node_or_null("MenuOverlay")
	if menu:
		menu.hide()
	paused = false
	var p = stage.get_node("Player")
	p.input_locked_for_test = true
	# Settle: particles, lights, batching (deferred) all live.
	for i in 150:
		await process_frame
	var draws := 0.0
	var prims := 0.0
	var n := 60
	for i in n:
		await process_frame
		draws += Performance.get_monitor(
			Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)
		prims += Performance.get_monitor(
			Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)
	print("SPAWN DRAWS avg %.0f  PRIMS avg %.0f" % [
		draws / n, prims / n])
	var holder = stage.get_node_or_null("BatchedDressing")
	if holder:
		var inst := 0
		for b in holder.get_children():
			inst += (b as MultiMeshInstance3D) \
					.multimesh.instance_count
		print("BATCHES %d  INSTANCES %d" % [
			holder.get_child_count(), inst])
	_census(stage)
	quit()

func _census(stage: Node) -> void:
	var groups: Dictionary = {}
	var total := 0
	var stack: Array = [stage]
	while not stack.is_empty():
		var nd: Node = stack.pop_back()
		for c in nd.get_children():
			stack.append(c)
		if not (nd is MeshInstance3D):
			continue
		var path := str(stage.get_path_to(nd))
		if not "/Dressing/" in path:
			continue
		var mi := nd as MeshInstance3D
		if mi.get_script() != null or mi.skin != null:
			continue
		if mi.mesh == null or mi.mesh.get_surface_count() != 1:
			continue
		total += 1
		var zone: String = path.split("/")[0]
		var key := zone + "|" + str(mi.mesh.get_rid().get_id()) \
			+ "|" + str(mi.cast_shadow)
		groups[key] = int(groups.get(key, 0)) + 1
	var batchable := 0
	var batch_count := 0
	for k in groups:
		if int(groups[k]) >= 2:
			batchable += int(groups[k])
			batch_count += 1
	print("DRESSING MIs %d  batchable %d in %d groups" % [
		total, batchable, batch_count])
