class_name GameOverOverlay
extends RefCounted
## Game-over screen (Phase E split of menu_overlay.gd):
## FALLEN — STAGE FAILED, built in code like the settings
## panel and shown when the player's game_over fires at 0
## lives. Saves are never deleted — RETRY simply reloads the
## stage with fresh lives. One instance lives on the
## MenuOverlay coordinator (o.game_over); its panel widgets
## are read by PauseMenu.close_settings when returning here.

var panel: PanelContainer = null
var stats: Label = null
var retry_btn: Button = null

func build(o) -> void:
	panel = PanelContainer.new()
	panel.name = "GameOver"
	panel.set_anchors_preset(Control.PRESET_CENTER)
	panel.anchor_left = 0.5
	panel.anchor_top = 0.5
	panel.anchor_right = 0.5
	panel.anchor_bottom = 0.5
	panel.offset_left = -300.0
	panel.offset_top = -180.0
	panel.offset_right = 300.0
	panel.offset_bottom = 180.0
	panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	panel.add_theme_stylebox_override("panel", MenuStyle.panel_style())
	var vb := VBoxContainer.new()
	vb.alignment = BoxContainer.ALIGNMENT_CENTER
	vb.add_theme_constant_override("separation", 14)
	panel.add_child(vb)
	var head := Label.new()
	head.text = "FALLEN — STAGE FAILED"
	head.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	MenuStyle.font_label(head, 30, Color(1.0, 0.45, 0.25), true)
	vb.add_child(head)
	stats = Label.new()
	stats.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	MenuStyle.font_label(stats, 15, Color(0.85, 0.84, 0.90))
	vb.add_child(stats)
	retry_btn = Button.new()
	retry_btn.text = "RETRY STAGE"
	MenuStyle.style_button(retry_btn)
	retry_btn.custom_minimum_size.x = 300.0
	retry_btn.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	retry_btn.pressed.connect(o._on_retry)
	vb.add_child(retry_btn)
	var sb := Button.new()
	sb.text = "SETTINGS"
	MenuStyle.style_button(sb)
	sb.custom_minimum_size.x = 300.0
	sb.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	sb.pressed.connect(o._open_settings_go)
	vb.add_child(sb)
	panel.visible = false
	o.add_child(panel)

func show(o) -> void:
	if not o._active or o.game_over_shown:
		return
	o.game_over_shown = true
	if o._player_ref != null:
		var rc: int = o._player_ref.relics.count() if o._player_ref.relics != null else 0
		stats.text = "GOLD BANKED %d · SPIRITS %d · RELICS %d/3" % [
			o._player_ref.banked_gold, o._player_ref.spirits, rc]
	panel.visible = true
	o.vignette.visible = true
	o.get_tree().paused = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	retry_btn.grab_focus()
	# show() runs inside a physics-frame signal emission;
	# in the web build the immediate grab can be lost, so
	# re-assert focus next frame (a keyboard player whose
	# Enter does nothing is stranded on this screen).
	retry_btn.grab_focus.call_deferred()

func retry(o) -> void:
	o.game_over_shown = false
	o.get_tree().paused = false
	TitleScreen.after_reload = true
	o.get_tree().reload_current_scene()

func open_settings_go(o) -> void:
	o._from_title = false
	o._from_game_over = true
	o.settings_shown = true
	panel.visible = false
	o.settings_panel.visible = true
	o.vignette.visible = true
	o.settings_panel.open()
