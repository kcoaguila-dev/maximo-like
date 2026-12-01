class_name MenuStyle
extends RefCounted
## Shared gothic styling for the menu overlay: obsidian panels,
## Cinzel labels/buttons, keycap badges, and the controls grid.
## Static only — menu_overlay.gd owns flow, this owns looks.

const FONT := preload("res://assets/fonts/Cinzel-Regular.ttf")
const FONT_B := preload("res://assets/fonts/Cinzel-Bold.ttf")
const GOLD := Color(0.93, 0.80, 0.45)
const IVORY := Color(0.88, 0.86, 0.90)
const DIM := Color(0.62, 0.61, 0.68)

static func panel_style() -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = Color(0.045, 0.05, 0.095, 0.97)
	s.border_color = Color(0.45, 0.42, 0.50)
	s.set_border_width_all(2)
	s.corner_radius_top_left = 3
	s.corner_radius_top_right = 3
	s.corner_radius_bottom_left = 3
	s.corner_radius_bottom_right = 3
	s.set_content_margin_all(22)
	return s

static func _btn_style(bg: Color, left_gold: bool = false) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.border_color = Color(0.32, 0.31, 0.38)
	s.set_border_width_all(1)
	if left_gold:
		s.border_width_left = 3
		s.border_color = GOLD
	s.set_content_margin_all(8)
	return s

static func style_button(b: Button) -> void:
	b.add_theme_font_override("font", FONT)
	b.add_theme_font_size_override("font_size", 17)
	b.add_theme_color_override("font_color", IVORY)
	b.add_theme_color_override("font_hover_color", GOLD)
	b.add_theme_color_override("font_focus_color", GOLD)
	b.add_theme_stylebox_override("normal", _btn_style(Color(0.10, 0.10, 0.14, 0.6)))
	b.add_theme_stylebox_override("hover", _btn_style(Color(0.17, 0.16, 0.23), true))
	b.add_theme_stylebox_override("focus", _btn_style(Color(0.17, 0.16, 0.23), true))
	b.add_theme_stylebox_override("pressed", _btn_style(Color(0.07, 0.07, 0.10)))

## The title screen's hero button: warm amber fill, dark text —
## matches the mockup's PLAY. Focus state is the brightest so the
## gamepad/keyboard focus reads instantly.
static func amber_button(b: Button) -> void:
	style_button(b)
	var dark := Color(0.16, 0.11, 0.03)
	b.add_theme_font_override("font", FONT_B)
	b.add_theme_color_override("font_color", dark)
	b.add_theme_color_override("font_hover_color", dark)
	b.add_theme_color_override("font_focus_color", dark)
	b.add_theme_color_override("font_pressed_color", dark)
	b.add_theme_stylebox_override("normal", _btn_style(Color(0.55, 0.39, 0.11), true))
	b.add_theme_stylebox_override("hover", _btn_style(Color(0.74, 0.53, 0.17), true))
	b.add_theme_stylebox_override("focus", _btn_style(Color(0.88, 0.65, 0.23), true))
	b.add_theme_stylebox_override("pressed", _btn_style(Color(0.45, 0.31, 0.08), true))

static func font_label(l: Label, size: int, color: Color, bold: bool = false) -> void:
	l.add_theme_font_override("font", FONT_B if bold else FONT)
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)

static func keycap(text: String) -> PanelContainer:
	var p := PanelContainer.new()
	var s := StyleBoxFlat.new()
	s.bg_color = Color(0.13, 0.13, 0.16)
	s.border_color = Color(0.42, 0.42, 0.47)
	s.border_width_left = 1
	s.border_width_right = 1
	s.border_width_top = 1
	s.border_width_bottom = 2
	s.corner_radius_top_left = 4
	s.corner_radius_top_right = 4
	s.corner_radius_bottom_left = 4
	s.corner_radius_bottom_right = 4
	s.content_margin_left = 7
	s.content_margin_right = 7
	s.content_margin_top = 2
	s.content_margin_bottom = 2
	p.add_theme_stylebox_override("panel", s)
	var l := Label.new()
	l.text = text
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	font_label(l, 11, Color(0.90, 0.90, 0.92))
	p.add_child(l)
	return p

static func build_controls(grid: GridContainer) -> void:
	for c in grid.get_children():
		c.queue_free()
	var rows: Array = [
		[["W", "A", "S", "D"], "MOVE"], [["C"], "HEAVY CHOP / AIR PLUNGE"],
		[["SPACE"], "JUMP ×2"], [["E"], "SHIELD THROW"],
		[["LMB"], "3-HIT COMBO"], [["SHIFT"], "DODGE ROLL"],
		[["RMB"], "GUARD / PARRY"], [["TAB"], "LOCK-ON"],
		[["F"], "SHRINE OFFERINGS"]]
	if not Input.get_connected_joypads().is_empty():
		rows += [[["LS"], "MOVE (PAD)"], [["RS"], "CAMERA"],
				[["A"], "JUMP / CONFIRM"], [["B"], "DODGE / BACK"],
				[["A", "L3"], "SHRINE OFFERINGS"], [["START"], "PAUSE"]]
	for r in rows:
		var cell := HBoxContainer.new()
		cell.add_theme_constant_override("separation", 6)
		for k in r[0]:
			cell.add_child(keycap(k))
		var lab := Label.new()
		lab.text = r[1]
		font_label(lab, 13, IVORY)
		cell.add_child(lab)
		grid.add_child(cell)
