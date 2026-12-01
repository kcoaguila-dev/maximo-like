extends SceneTree
## Phase 1 integration: real player in the real greybox gym, driven through
## the controller's public test API. Run after run_tests.gd passes:
## godot --headless --path . --script res://tests/run_integration.gd

var failures: int = 0
var total: int = 0

func check(cond: bool, name: String) -> void:
	total += 1
	if cond:
		print("PASS ", name)
	else:
		failures += 1
		print("FAIL ", name)

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var gym: Node = load("res://src/world/stages/greybox_gym.tscn").instantiate()
	root.add_child(gym)
	var p = gym.get_node("Player")
	p.input_locked_for_test = true
	for i in 40:
		await physics_frame
	check(p.is_on_floor(), "player falls and lands on gym floor")
	var start_z: float = p.global_position.z
	p.set_move(Vector2(0, -1))
	for i in 30:
		await physics_frame
	p.set_move(Vector2.ZERO)
	check(start_z - p.global_position.z > 1.0, "player runs forward under input")
	for i in 20:
		await physics_frame
	# Jump, then double jump mid-air, then land.
	p.do_jump_press()
	for i in 5:
		await physics_frame
	check(not p.is_on_floor(), "jump leaves the floor")
	# Wait until near the apex (vy spent) so a velocity rebound can only
	# come from the double jump itself, not the first jump's residue.
	var waited: int = 0
	while p.velocity.y > 1.0 and waited < 60:
		await physics_frame
		waited += 1
	p.do_jump_press()
	await physics_frame
	await physics_frame
	check(p.velocity.y > 3.0, "double jump re-launches mid-air")
	# A third press must NOT relaunch.
	while p.velocity.y > 1.0 and waited < 120:
		await physics_frame
		waited += 1
	p.do_jump_press()
	await physics_frame
	await physics_frame
	check(p.velocity.y < 3.0, "third jump denied in integration")
	var landed: bool = false
	for i in 240:
		await physics_frame
		if p.is_on_floor():
			landed = true
			break
	check(landed, "player lands after double jump")
	# Heroic PS2 framing defaults (tuning-driven).
	var rig0 = p.get_node("CameraRig")
	check(absf(rig0.pitch - p.cfg.camera_default_pitch) < 0.001 and absf(rig0.pitch + 0.16) < 0.001, "camera default pitch is the flat heroic -0.16")
	check(absf(rig0.get_node("SpringArm3D").spring_length - 5.3) < 0.001, "camera distance tightened to 5.3")
	# The rig damps elevation hops now: let the smoothed pivot settle
	# at rest, then hold it to the same exact shoulder height.
	for i in 120:
		await process_frame
		if absf(rig0.position.y - 1.5) < 0.001:
			break
	check(absf(rig0.position.y - 1.5) < 0.001, "camera pivot settles at shoulder height 1.5")
	# Soft lock-on steers the rig yaw toward the dummy.
	var rig = p.get_node("CameraRig")
	rig.lock_target = gym.get_node("LockOnDummy")
	rig.yaw = 2.5
	var before: float = rig.yaw
	for i in 30:
		await process_frame
	check(absf(wrapf(rig.yaw - before, -PI, PI)) > 0.05, "lock-on steers camera yaw")
	# Close-quarters fade: compress the spring hard and the
	# knight ghosts instead of filling the screen with the
	# inside of his helmet; restore the boom and he returns.
	rig.lock_target = null
	rig.spring.spring_length = 0.4
	for i in 10:
		await process_frame
	check(rig._hero_faded, "camera: knight fades when the spring is fully compressed")
	rig.spring.spring_length = p.cfg.camera_distance
	for i in 10:
		await process_frame
	check(not rig._hero_faded, "camera: knight restores at normal boom distance")
	# Moving ground prefab: loads in a live scene, syncs to
	# physics, and runs its ping-pong cycle on explicit timings.
	var plat: Node3D = load(
		"res://src/world/prefabs/moving_platform.tscn").instantiate()
	plat.set("profile", "custom")
	plat.set("offset", Vector3(2.5, 0, 0))
	plat.set("cycle_time", 0.8)
	plat.set("dwell_time", 0.2)
	plat.position = Vector3(10, 4, 10)
	gym.add_child(plat)
	for i in 45:
		await physics_frame
	check(plat.sync_to_physics
		and plat.position.x - 10.0 > 1.2,
		"moving platform runs its cycle in-scene",
	)
	print("---")
	print(total, " checks, ", failures, " failures")
	if failures == 0:
		print("INTEGRATION PASSED")
		quit(0)
	else:
		print("INTEGRATION FAILED")
		quit(1)
