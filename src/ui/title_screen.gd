class_name TitleScreen
extends RefCounted
## Title screen behavior (Phase E split of menu_overlay.gd):
## showing the title, starting play, and the gamepad status
## line. Static helpers taking the MenuOverlay coordinator,
## which keeps the screen-state vars and the input routing.

static func show_title(o) -> void:
	o.title_shown = true
	o.title_panel.visible = true
	var pst: Node = o.get_node_or_null("PressStart")
	if pst != null:
		pst.visible = true
	# No HUD over the title art — it fades in when play starts.
	var hud: CanvasLayer = o._hud()
	if hud != null:
		hud.visible = false
	o.get_tree().paused = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	o.get_node("Title/VBox/Play").grab_focus()

static func on_play(o) -> void:
	o.title_shown = false
	o.title_panel.visible = false
	var pst: Node = o.get_node_or_null("PressStart")
	if pst != null:
		pst.visible = false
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
