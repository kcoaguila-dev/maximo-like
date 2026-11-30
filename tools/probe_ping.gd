extends SceneTree
## Repro probe: idle at the Stage 1 spawn for ~14 s of physics. Every
## RollingBell roll start plays one global bell_chime (AudioManager pool
## is non-positional), so count roll starts via the bell's visible flag
## and log every distinct cue the AudioManager plays.
## godot --headless --path . --script res://tools/probe_ping.gd

func _initialize() -> void:
	_run.call_deferred()

func _find(node: Node, node_name: String) -> Node:
	if node.name == node_name:
		return node
	for c in node.get_children():
		var hit = _find(c, node_name)
		if hit != null:
			return hit
	return null

func _run() -> void:
	var stage = load("res://src/world/stages/stage_01_graveyard.tscn").instantiate()
	root.add_child(stage)
	await physics_frame
	await physics_frame
	var am = stage.get_node_or_null("AudioManager")
	var bell = _find(stage, "RollingBell")
	print("PROBE audio_manager=", am != null, " bell=", bell != null)
	var rolls: int = 0
	var was_visible: bool = false
	var last: String = ""
	var frames: int = 14 * 60
	for i in frames:
		await physics_frame
		if bell != null:
			if bell.visible and not was_visible:
				rolls += 1
				print("PROBE frame ", i, " roll start #", rolls, " (global chime)")
			was_visible = bell.visible
		if am != null and am.last_cue != last:
			last = am.last_cue
			if last != "":
				print("PROBE frame ", i, " audio cue=", last)
	print("PROBE DONE rolls=", rolls, " in 14 s at spawn")
	quit()
