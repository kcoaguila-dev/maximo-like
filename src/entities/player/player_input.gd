class_name PlayerInput
extends RefCounted
## All real input polling, extracted from player_controller.gd.
## Two layers are merged every frame: (1) the InputMap actions from
## project.godot (keyboard + mouse + joypad), and (2) a RAW joypad
## layer that reads every connected device directly (axes + standard
## button indices, edge-detected here). The raw layer exists because
## on some browsers / TV stacks the action-event layer drops or
## misroutes pad input while the devices themselves read fine —
## with it, a connected pad always drives the game. Tests bypass
## this class entirely via the controller's do_* hooks.

const RAW_BUTTONS: Dictionary = {"jump": JOY_BUTTON_A, "attack": JOY_BUTTON_X,
		"dodge": JOY_BUTTON_B, "plunge": JOY_BUTTON_Y,
		"guard": JOY_BUTTON_LEFT_SHOULDER, "shield_throw": JOY_BUTTON_RIGHT_SHOULDER,
		"lock_on": JOY_BUTTON_RIGHT_STICK, "soul_weapon_toggle": JOY_BUTTON_DPAD_RIGHT}

var _prev: Dictionary = {}

func _raw_down(action: String) -> bool:
	var idx: int = RAW_BUTTONS[action]
	for dev in Input.get_connected_joypads():
		if Input.is_joy_button_pressed(dev, idx):
			return true
	return false

func _down(action: String) -> bool:
	return Input.is_action_pressed(action) or _raw_down(action)

func _just(action: String) -> bool:
	var now: bool = _down(action)
	var was: bool = bool(_prev.get(action, false))
	_prev[action] = now
	return now and not was

## Unpause button bleed (2026-12-02): the press that clicks
## PLAY / Resume / Close (Cross, Space, Circle) is still
## physically down when the tree unpauses, and poll() has not
## run while paused, so _prev is stale-false and the first
## gameplay frame would read that held button as a fresh
## rising edge — an instant jump or dodge. The controller
## calls sync_held() on NOTIFICATION_UNPAUSED: snapshot every
## polled action's live state into _prev, so a button held
## across the unpause cannot fire _just() until it is
## released and pressed again.
func sync_held() -> void:
	for action in RAW_BUTTONS:
		_prev[action] = _down(action)

## Mark one action held (same guard as sync_held, single
## action; used by tests and any future targeted caller).
func mark_held(action: String) -> void:
	_prev[action] = true

## Pure form of sync_held (unit-tested): mark every action
## whose entry in down_map is true as held.
func sync_held_from(down_map: Dictionary) -> void:
	for action in down_map:
		if bool(down_map[action]):
			_prev[action] = true

## Strongest raw left-stick vector across devices (radial deadzone),
## or ZERO when every stick is at rest.
func _raw_move() -> Vector2:
	var best := Vector2.ZERO
	for dev in Input.get_connected_joypads():
		var v := Vector2(Input.get_joy_axis(dev, JOY_AXIS_LEFT_X),
				Input.get_joy_axis(dev, JOY_AXIS_LEFT_Y))
		if v.length() > 1.0:
			v = v.normalized()
		if v.length() > best.length():
			best = v
	if best.length() < 0.2:
		return Vector2.ZERO
	return best * ((best.length() - 0.2) / 0.8)

func poll(p, delta: float) -> void:
	var mv: Vector2 = Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	var raw_mv: Vector2 = _raw_move()
	if raw_mv.length() > mv.length():
		mv = raw_mv
	p.set_move(mv)
	if _just("jump"):
		# Cross context split (the Triangle pattern): with an
		# actionable interact prompt up and the knight grounded,
		# the jump press interacts instead of jumping. Airborne
		# presses and prompt-free presses always jump.
		if jump_press_interacts(p.interact_prompt_active(), p.is_on_floor()):
			p.do_interact_press()
		else:
			p.do_jump_press()
	if _just("plunge"):
		# Triangle / C: Air Plunge in mid-air, Heavy Overhead
		# Chop while grounded — one button, floor decides.
		if not p.is_on_floor():
			p.do_plunge_press()
		else:
			p.do_heavy_attack_press()
	elif _just("attack"):
		# Clean plunge: attack while airborne and falling plunges.
		# No backward/S hold required.
		if not p.is_on_floor() and p.velocity.y < 0.0:
			p.do_plunge_press()
		else:
			p.do_attack_press()
	p.do_guard(_down("guard"))
	if _just("shield_throw"):
		p.try_throw_shield()
	if _just("dodge"):
		p.do_dodge_press()
	if _just("soul_weapon_toggle"):
		p.do_soul_weapon_press()
	if _just("lock_on"):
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

## Pure helper (unit-tested): the Cross/jump context split.
## A jump press becomes an interact press only while an
## actionable interact prompt is registered AND the knight
## is grounded; every other press jumps. Applies to the jump
## action however it was pressed (Cross, Space) — the prompt
## state is what decides, not the device.
static func jump_press_interacts(prompt_up: bool, grounded: bool) -> bool:
	return prompt_up and grounded

## Pure helper (unit-tested): the longest vector wins, so a resting
## pad never overrides the one actually being pushed.
static func strongest_look(vectors: Array) -> Vector2:
	var best := Vector2.ZERO
	for v in vectors:
		if (v as Vector2).length() > best.length():
			best = v
	return best
