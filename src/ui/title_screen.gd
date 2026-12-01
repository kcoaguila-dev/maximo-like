class_name TitleScreen
extends RefCounted
## Title screen behavior (Phase E split of menu_overlay.gd):
## showing the title, starting play, and the gamepad status
## line. Static helpers taking the MenuOverlay coordinator,
## which keeps the screen-state vars and the input routing.

## Set by the reload callers (game-over retry, pause
## restart) just before reload_current_scene: the title that
## follows a reload must pause a few frames late (see
## show_title). Statics survive the reload; boot leaves it
## false and pauses instantly, as before.
static var after_reload: bool = false

static func show_title(o) -> void:
	o.title_shown = true
	o.title_panel.visible = true
	var pst: Node = o.get_node_or_null("PressStart")
	if pst != null:
		pst.visible = true
	# Debug Mode teaches itself (Kazuo, 2026-12-01: he asked
	# for the fly-around tools the probes use — F9 has always
	# opened the panel, nothing ever said so).
	var hint: Node = o.get_node_or_null("DebugHint")
	if hint == null:
		var lab := Label.new()
		lab.name = "DebugHint"
		lab.text = "F9 — DEBUG MODE · FLY / WARP / SPAWN"
		lab.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		lab.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
		lab.position = Vector2(12, -30)
		lab.size = Vector2(420, 20)
		MenuStyle.font_label(lab, 12, MenuStyle.GOLD)
		o.add_child(lab)
	else:
		hint.visible = true
	# No HUD over the title art — it fades in when play starts.
	var hud: CanvasLayer = o._hud()
	if hud != null:
		hud.visible = false
	# After a scene reload, pause a few frames late
	# (MenuOverlay._pause_for_title): the new scene's deferred
	# calls can run before its first _process, and pausing
	# instantly froze the title backdrop inside the player
	# model. At boot the pause lands after a live frame
	# anyway, so pause instantly there.
	if after_reload:
		after_reload = false
		o._pause_for_title()
	else:
		o.get_tree().paused = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	o.get_node("Title/VBox/Play").grab_focus()

static func on_play(o) -> void:
	o.title_shown = false
	o.title_panel.visible = false
	var pst: Node = o.get_node_or_null("PressStart")
	if pst != null:
		pst.visible = false
	var hint: Node = o.get_node_or_null("DebugHint")
	if hint != null:
		hint.visible = false
	o.get_tree().paused = false
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	var hud: CanvasLayer = o._hud()
	if hud != null:
		hud.visible = true
		# CanvasLayer has no modulate of its own — fade the
		# Control children in instead (the old code threw a
		# script error on every Play press).
		var tw: Tween = o.create_tween()
		for c in hud.get_children():
			if c is CanvasItem:
				(c as CanvasItem).modulate.a = 0.0
				tw.parallel().tween_property(c, "modulate:a", 1.0, 0.35)

## The title's gamepad status line, refreshed by the pad poll
## so a dead pad is visible before it costs a run.
static func update_pad_status(o) -> void:
	var pads: Array = Input.get_connected_joypads()
	var txt: String = "GAMEPAD: NONE — PRESS ANY PAD BUTTON TO WAKE IT" \
			if pads.is_empty() else "GAMEPAD: " + Input.get_joy_name(pads[0])
	if txt == o._pad_status_text:
		return
	o._pad_status_text = txt
	var lab: Label = o.get_node_or_null("Title/VBox/PadStatus") as Label
	if lab != null:
		lab.text = txt
		MenuStyle.font_label(lab, 12, MenuStyle.GOLD)
	# The big bottom line carries the same diagnosis in
	# plain words: no pad seen vs pad ready.
	var pst2 := o.get_node_or_null("PressStart") as Label
	if pst2 != null:
		pst2.text = "NO GAMEPAD SEEN — PRESS ANY PAD BUTTON TO WAKE IT · ENTER ALSO STARTS" \
				if pads.is_empty() else "PRESS START ON YOUR GAMEPAD — OR ENTER"
