extends SceneTree
## Regenerates the [input] section of project.godot from the binding table
## below (single source of truth for actions). Run once after editing:
## godot --headless --path . --script res://tools/build_input_map.gd
## PlayerInput polls these actions; joypad buttons/axes are InputMap events,
## so keyboard, mouse, and gamepad all flow through the same action names.

func key(k: int) -> InputEventKey:
	var e := InputEventKey.new()
	e.device = -1
	e.physical_keycode = k
	return e

func mouse(b: int) -> InputEventMouseButton:
	var e := InputEventMouseButton.new()
	e.device = -1
	e.button_index = b
	return e

func joy_btn(b: int) -> InputEventJoypadButton:
	var e := InputEventJoypadButton.new()
	e.device = -1
	e.button_index = b
	return e

func joy_axis(axis: int, value: float) -> InputEventJoypadMotion:
	var e := InputEventJoypadMotion.new()
	e.device = -1
	e.axis = axis
	e.axis_value = value
	return e

func _initialize() -> void:
	var table: Dictionary = {
		"move_left": [key(KEY_A), key(KEY_LEFT), joy_axis(JOY_AXIS_LEFT_X, -1.0)],
		"move_right": [key(KEY_D), key(KEY_RIGHT), joy_axis(JOY_AXIS_LEFT_X, 1.0)],
		"move_forward": [key(KEY_W), key(KEY_UP), joy_axis(JOY_AXIS_LEFT_Y, -1.0)],
		"move_back": [key(KEY_S), key(KEY_DOWN), joy_axis(JOY_AXIS_LEFT_Y, 1.0)],
		"jump": [key(KEY_SPACE), joy_btn(JOY_BUTTON_A)],
		"attack": [mouse(MOUSE_BUTTON_LEFT), key(KEY_J), joy_btn(JOY_BUTTON_X)],
		"plunge": [key(KEY_C), key(KEY_Q), joy_btn(JOY_BUTTON_Y), joy_axis(JOY_AXIS_TRIGGER_RIGHT, 1.0)],
		"guard": [mouse(MOUSE_BUTTON_RIGHT), key(KEY_K), joy_btn(JOY_BUTTON_LEFT_SHOULDER)],
		"shield_throw": [key(KEY_L), key(KEY_E), joy_btn(JOY_BUTTON_RIGHT_SHOULDER)],
		"dodge": [key(KEY_SHIFT), joy_btn(JOY_BUTTON_B)],
		"lock_on": [key(KEY_TAB), mouse(MOUSE_BUTTON_MIDDLE), joy_btn(JOY_BUTTON_RIGHT_STICK), joy_axis(JOY_AXIS_TRIGGER_LEFT, 1.0)],
		"interact": [key(KEY_F), joy_btn(JOY_BUTTON_LEFT_STICK)],
		# Soul Weapon toggle: T on keys, D-pad Right on pad —
		# the standard weapon-swap spot (the D-pad is otherwise
		# unused; movement is the left stick). Q and LT stay
		# with plunge and lock-on.
		"soul_weapon_toggle": [key(KEY_T), joy_btn(JOY_BUTTON_DPAD_RIGHT)],
	}
	for action in table:
		ProjectSettings.set_setting("input/" + action, {"deadzone": 0.2, "events": table[action]})
	var err: int = ProjectSettings.save()
	print("input map saved, err=", err)
	quit(0 if err == OK else 1)
