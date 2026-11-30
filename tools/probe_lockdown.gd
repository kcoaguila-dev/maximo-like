extends SceneTree
## Debug probe: drive the catacomb lockdown exactly like run_stage1
## and print the state of every wave enemy after the kill calls.
## godot --headless --path . --script res://tools/probe_lockdown.gd

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var stage = load("res://src/world/stages/stage_01_graveyard.tscn").instantiate()
	root.add_child(stage)
	await physics_frame
	await physics_frame
	var p = stage.get_node("Player")
	p.input_locked_for_test = true
	var lk = stage.get_node("Zone5/AmbushLockdown")
	p.invuln_left = 99.0
	p.global_position = Vector3(30, 6.3, -62)
	p.velocity = Vector3.ZERO
	for i in 40:
		await physics_frame
		if lk.triggered and lk.bars_down:
			break
	print("PROBE triggered=", lk.triggered, " wave=", lk._wave, " n=", lk.wave_enemies.size())
	for e in lk.wave_enemies.duplicate():
		e.take_hit(999, e.global_position + Vector3(1, 0, 0))
	for i in 60:
		await physics_frame
		if lk._wave == 2 and lk.wave_enemies.size() == 2:
			break
	print("PROBE wave2 n=", lk.wave_enemies.size())
	for e in lk.wave_enemies:
		print("PROBE  enemy ", e.name, " scene=", e.scene_file_path.get_file(),
			" hp=", e.hp, " dead=", e.dead, " pos=", e.global_position)
	for e in lk.wave_enemies.duplicate():
		var fwd: Vector3 = -e.global_transform.basis.z
		fwd.y = 0.0
		print("PROBE  pre-kill ", e.name, " fwd=", fwd.normalized(),
			" rot_y=", snappedf(rad_to_deg(e.rotation.y), 1),
			" state=", e.state if "state" in e else "?")
		var r = e.take_hit(999, e.global_position + Vector3(1, 0, 0))
		print("PROBE  take_hit -> ", r, " hp=", e.hp, " dead=", e.dead)
	for i in 30:
		await physics_frame
	print("PROBE after: cleared=", lk.cleared, " bars_down=", lk.bars_down,
		" kills=", stage.kills)
	for e in lk.wave_enemies:
		print("PROBE  left ", e.name, " hp=", e.hp, " dead=", e.dead)
	quit()
