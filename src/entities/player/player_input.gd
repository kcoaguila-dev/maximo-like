class_name PlayerInput
extends RefCounted
## All real input polling, extracted from player_controller.gd.
## Uses the InputMap actions defined in project.godot (keyboard + mouse +
## joypad: left stick move, right stick camera, South jump, West attack,
## North plunge, L1 guard, R1 shield throw, R3 lock-on). Tests bypass this class
## entirely via the controller's do_* hooks (input_locked_for_test).

func poll(p, delta: float) -> void:
	p.set_move(Input.get_vector("move_left", "move_right", "move_forward", "move_back"))
	if Input.is_action_just_pressed("jump"):
		p.do_jump_press()
	if Input.is_action_just_pressed("plunge"):
		if not p.is_on_floor():
			p.do_plunge_press()
	elif Input.is_action_just_pressed("attack"):
		# Clean plunge: attack while airborne and falling plunges.
		# No backward/S hold required.
		if not p.is_on_floor() and p.velocity.y < 0.0:
			p.do_plunge_press()
		else:
			p.do_attack_press()
	p.do_guard(Input.is_action_pressed("guard"))
	if Input.is_action_just_pressed("shield_throw"):
		p.try_throw_shield()
	if Input.is_action_just_pressed("dodge"):
		p.do_dodge_press()
	if Input.is_action_just_pressed("lock_on"):
		p.toggle_lock_on()
	# Right-stick camera: poll EVERY connected joypad (the old code
	# hardcoded device 0, so a pad on slot 1+ never moved the camera)
	# and merge with the cam_* InputMap actions; the strongest wins.
	# Deadzone / sensitivity / invert shaping lives in CameraRig.
	_ensure_cam_actions()
	var per_device: Array = []
	for dev in Input.get_connected_joypads():
		per_device.append(Vector2(Input.get_joy_axis(dev, JOY_AXIS_RIGHT_X),
				Input.get_joy_axis(dev, JOY_AXIS_RIGHT_Y)))
	var look: Vector2 = strongest_look(per_device)
	var act: Vector2 = Input.get_vector("cam_left", "cam_right", "cam_up", "cam_down")
	if act.length() > look.length():
		look = act
	if look.length() > 0.001 and p.rig:
		p.rig.apply_joy_look(look, delta)

static var _actions_ready: bool = false

## Register cam_left/right/up/down (deadzone 0 — the rig shapes the
## vector) bound to the right stick on all devices, unless the project
## or the user already bound them.
static func _ensure_cam_actions() -> void:
	if _actions_ready:
		return
	_actions_ready = true
	var defs: Array = [["cam_left", JOY_AXIS_RIGHT_X, -1.0],
			["cam_right", JOY_AXIS_RIGHT_X, 1.0],
			["cam_up", JOY_AXIS_RIGHT_Y, -1.0],
			["cam_down", JOY_AXIS_RIGHT_Y, 1.0]]
	for d in defs:
		if not InputMap.has_action(d[0]):
			InputMap.add_action(d[0], 0.0)
		var has_motion := false
		for e in InputMap.action_get_events(d[0]):
			if e is InputEventJoypadMotion:
				has_motion = true
		if not has_motion:
			var ev := InputEventJoypadMotion.new()
			ev.axis = d[1]
			ev.axis_value = d[2]
			InputMap.action_add_event(d[0], ev)

## Pure helper (unit-tested): the longest vector wins, so a resting
## pad never overrides the one actually being pushed.
static func strongest_look(vectors: Array) -> Vector2:
	var best := Vector2.ZERO
	for v in vectors:
		if (v as Vector2).length() > best.length():
			best = v
	return best
