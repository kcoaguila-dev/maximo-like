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
	# Right-stick camera (axes are also covered for mouse in CameraRig).
	var look: Vector2 = Vector2(Input.get_joy_axis(0, JOY_AXIS_RIGHT_X), Input.get_joy_axis(0, JOY_AXIS_RIGHT_Y))
	if look.length() > 0.18 and p.rig:
		p.rig.apply_joy_look(look, delta)
