extends PanelContainer
## Settings panel UI, built in code into $Body: gamepad right-stick
## sensitivity + deadzone, invert X/Y, mouse sensitivity, and a live
## gamepad readout. Writes go to the GameSettings statics + save.
## Process mode inherits the overlay's ALWAYS, so the readout ticks
## while the tree is paused.

signal closed

const FONT := preload("res://assets/fonts/Cinzel-Regular.ttf")
const FONT_B := preload("res://assets/fonts/Cinzel-Bold.ttf")
const GOLD := Color(0.93, 0.80, 0.45)
const IVORY := Color(0.88, 0.86, 0.90)

var _pad_s: HSlider
var _dz_s: HSlider
var _mouse_s: HSlider
var _bgm_s: HSlider
var _sfx_s: HSlider
var _pad_label: Label
var _stick_label: Label

func _font(l: Control, size: int, color: Color, bold: bool = false) -> void:
	l.add_theme_font_override("font", FONT_B if bold else FONT)
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)

func _ready() -> void:
	GameSettings.ensure_loaded()
	var body: VBoxContainer = $Body
	body.add_theme_constant_override("separation", 10)
	var title := Label.new()
	title.text = "SETTINGS"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_font(title, 26, GOLD, true)
	body.add_child(title)
	var pad := _slider_row(body, "Right-Stick Sensitivity", 0.5, 5.0, 0.1, GameSettings.pad_sensitivity)
	_pad_s = pad[0]
	_pad_s.value_changed.connect(func(v: float) -> void:
		GameSettings.pad_sensitivity = v
		GameSettings.save_settings()
		(pad[1] as Label).text = "%.1f" % v)
	var dz := _slider_row(body, "Stick Deadzone", 0.05, 0.40, 0.01, GameSettings.deadzone)
	_dz_s = dz[0]
	_dz_s.value_changed.connect(func(v: float) -> void:
		GameSettings.deadzone = v
		GameSettings.save_settings()
		(dz[1] as Label).text = "%.2f" % v)
	var ms := _slider_row(body, "Mouse Sensitivity", 0.2, 3.0, 0.05, GameSettings.mouse_sensitivity)
	_mouse_s = ms[0]
	_mouse_s.value_changed.connect(func(v: float) -> void:
		GameSettings.mouse_sensitivity = v
		GameSettings.save_settings()
		(ms[1] as Label).text = "%.2f" % v)
	var bgm := _slider_row(body, "BGM Volume", 0.0, 100.0, 1.0, GameSettings.bgm_volume * 100.0)
	_bgm_s = bgm[0]
	(bgm[1] as Label).text = "%d%%" % int(GameSettings.bgm_volume * 100.0)
	_bgm_s.value_changed.connect(func(v: float) -> void:
		GameSettings.bgm_volume = v / 100.0
		GameSettings.save_settings()
		(bgm[1] as Label).text = "%d%%" % int(v))
	var sfx := _slider_row(body, "SFX Volume", 0.0, 100.0, 1.0, GameSettings.sfx_volume * 100.0)
	_sfx_s = sfx[0]
	(sfx[1] as Label).text = "%d%%" % int(GameSettings.sfx_volume * 100.0)
	_sfx_s.value_changed.connect(func(v: float) -> void:
		GameSettings.sfx_volume = v / 100.0
		GameSettings.save_settings()
		(sfx[1] as Label).text = "%d%%" % int(v))
	_check_row(body, "Invert Camera X", GameSettings.invert_x, func(on: bool) -> void:
		GameSettings.invert_x = on
		GameSettings.save_settings())
	_check_row(body, "Invert Camera Y", GameSettings.invert_y, func(on: bool) -> void:
		GameSettings.invert_y = on
		GameSettings.save_settings())
	_check_row(body, "Auto-Align Camera", GameSettings.auto_align_camera, func(on: bool) -> void:
		GameSettings.auto_align_camera = on
		GameSettings.save_settings())
	_pad_label = Label.new()
	_font(_pad_label, 13, IVORY)
	body.add_child(_pad_label)
	_stick_label = Label.new()
	_font(_stick_label, 13, GOLD)
	body.add_child(_stick_label)
	var back := Button.new()
	back.text = "Back"
	_font(back, 16, IVORY)
	back.pressed.connect(func() -> void: closed.emit())
	body.add_child(back)

func _slider_row(parent: VBoxContainer, text: String, mn: float, mx: float,
		step: float, val: float) -> Array:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	var lab := Label.new()
	lab.text = text
	lab.custom_minimum_size = Vector2(215, 0)
	_font(lab, 14, IVORY)
	row.add_child(lab)
	var s := HSlider.new()
	s.min_value = mn
	s.max_value = mx
	s.step = step
	s.value = val
	s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(s)
	var v := Label.new()
	v.text = ("%.2f" % val) if step < 0.1 else ("%.1f" % val)
	v.custom_minimum_size = Vector2(44, 0)
	_font(v, 14, GOLD)
	row.add_child(v)
	parent.add_child(row)
	return [s, v]

static var _icons: Dictionary = {}

## Crisp iron-bordered checkbox icons (the default theme's unchecked
## box is nearly invisible on the obsidian panel).
static func _check_icon(checked: bool) -> ImageTexture:
	if _icons.has(checked):
		return _icons[checked]
	var img := Image.create(18, 18, false, Image.FORMAT_RGBA8)
	img.fill(Color(0.10, 0.10, 0.13))
	var edge := Color(0.58, 0.56, 0.62)
	for i in 18:
		img.set_pixel(i, 0, edge)
		img.set_pixel(i, 17, edge)
		img.set_pixel(0, i, edge)
		img.set_pixel(17, i, edge)
	if checked:
		var g := Color(0.98, 0.80, 0.30)
		for t in 5:
			img.set_pixel(4 + t, 9 + t, g)
			img.set_pixel(4 + t, 10 + t, g)
		for t in 7:
			img.set_pixel(8 + t, 13 - t, g)
			img.set_pixel(8 + t, 12 - t, g)
	var tex := ImageTexture.create_from_image(img)
	_icons[checked] = tex
	return tex

func _check_row(parent: VBoxContainer, text: String, val: bool, on_toggle: Callable) -> void:
	var c := CheckBox.new()
	c.text = text
	c.button_pressed = val
	_font(c, 14, IVORY)
	c.add_theme_icon_override("unchecked", _check_icon(false))
	c.add_theme_icon_override("checked", _check_icon(true))
	c.toggled.connect(on_toggle)
	parent.add_child(c)

func open() -> void:
	_pad_s.value = GameSettings.pad_sensitivity
	_dz_s.value = GameSettings.deadzone
	_mouse_s.value = GameSettings.mouse_sensitivity
	_bgm_s.value = GameSettings.bgm_volume * 100.0
	_sfx_s.value = GameSettings.sfx_volume * 100.0
	_pad_s.grab_focus()

func _process(_delta: float) -> void:
	if not visible:
		return
	var pads := Input.get_connected_joypads()
	if pads.is_empty():
		_pad_label.text = "Gamepad: none connected"
		_stick_label.text = "Right stick: —"
		return
	var extra: String = "  (+%d more)" % (pads.size() - 1) if pads.size() > 1 else ""
	_pad_label.text = "Gamepad: " + Input.get_joy_name(pads[0]) + extra
	var v := Vector2.ZERO
	for d in pads:
		var w := Vector2(Input.get_joy_axis(d, JOY_AXIS_RIGHT_X),
				Input.get_joy_axis(d, JOY_AXIS_RIGHT_Y))
		if w.length() > v.length():
			v = w
	_stick_label.text = "Right stick:  X %+0.2f   Y %+0.2f" % [v.x, v.y]
