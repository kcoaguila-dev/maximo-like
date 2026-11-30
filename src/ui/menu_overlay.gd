class_name MenuOverlay
extends CanvasLayer
## Title + pause overlay for Stage 1 (web/demo glue), gothic styled
## via menu_style.gd, with a Settings panel (game_settings.gd /
## settings_panel.gd). Esc or gamepad Start toggles pause; Esc backs
## out of Settings. Automated runs skip it entirely — headless
## display or player.input_locked_for_test — so tests, the bot, and
## captures never meet a paused tree.

var title_shown: bool = false
var pause_shown: bool = false
var settings_shown: bool = false
var game_over_shown: bool = false
var _from_game_over: bool = false
var _player_ref: Node = null
var _go_panel: PanelContainer = null
var _go_stats: Label = null
var _go_retry: Button = null
var _active: bool = false
## The same physical Start press reaches this overlay twice: as
## an _input event and as a _process poll edge. The first
## delivery consumes the press; the echo is ignored until the
## button is seen released (poll mask or release event). Without
## this, Start paused and instantly resumed - "the pause button
## does nothing".
var _start_consumed: bool = false
var _from_title: bool = false
var _pad_mask_prev: int = 0
var _pad_poll_t: float = 0.0
var _pad_status_text: String = ""
var _joy_input_frame: int = -1

@onready var title_panel: PanelContainer = $Title
@onready var pause_panel: PanelContainer = $Pause
@onready var settings_panel: PanelContainer = $Settings
@onready var vignette: ColorRect = $Vignette

static var _ui_actions_ready: bool = false

## Guarantee gamepad confirm/back on the built-in UI actions (some
## platforms / WebGL builds drop the default joypad bindings): South
## (A / Cross) joins ui_accept, East (B / Circle) joins ui_cancel.
static func _ensure_ui_actions() -> void:
	if _ui_actions_ready:
		return
	_ui_actions_ready = true
	for pair in [["ui_accept", JOY_BUTTON_A], ["ui_cancel", JOY_BUTTON_B]]:
		var found := false
		for e in InputMap.action_get_events(pair[0]):
			if e is InputEventJoypadButton and e.button_index == pair[1]:
				found = true
		if not found:
			var ev := InputEventJoypadButton.new()
			ev.button_index = pair[1]
			InputMap.action_add_event(pair[0], ev)

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	layer = 10
	_ensure_ui_actions()
	$Title/VBox/Play.pressed.connect(_on_play)
	$Title/VBox/SettingsBtn.pressed.connect(func() -> void: _open_settings(true))
	$Pause/VBox/Resume.pressed.connect(_on_resume)
	$Pause/VBox/SettingsBtn.pressed.connect(func() -> void: _open_settings(false))
	$Pause/VBox/Restart.pressed.connect(_on_restart)
	settings_panel.closed.connect(_close_settings)
	_build_game_over()
	_hook_player.call_deferred()
	_wire_ui_sounds()
	_style()
	MenuStyle.build_controls($Pause/VBox/ControlsGrid)
	Input.joy_connection_changed.connect(
			func(_d: int, _c: bool) -> void: MenuStyle.build_controls($Pause/VBox/ControlsGrid))
	_check_skip.call_deferred()

## UI sounds: focus ticks on every focusable control, confirm on
## button presses — played through the scene's AudioManager (found
## by group; silent when a scene has none). Resume and the
## Settings Back button are excluded here: their handlers play
## ui_back themselves.
func _ui_cue(cue: String) -> void:
	var am := get_tree().get_first_node_in_group("audio_manager")
	if am != null and am.has_method("play"):
		am.play(cue)

func _wire_ui_sounds() -> void:
	var resume_btn: BaseButton = $Pause/VBox/Resume
	for c in find_children("", "Control", true, false):
		var ctl := c as Control
		if ctl.focus_mode != Control.FOCUS_NONE \
				and not ctl.focus_entered.is_connected(_on_ui_focus):
			ctl.focus_entered.connect(_on_ui_focus)
		if ctl is BaseButton:
			var b := ctl as BaseButton
			if not b.pressed.is_connected(_on_ui_press):
				b.pressed.connect(_on_ui_press.bind(b, resume_btn))

func _on_ui_focus() -> void:
	_ui_cue("ui_focus")

func _on_ui_press(b: BaseButton, resume_btn: BaseButton) -> void:
	if b == resume_btn or b.text == "Back":
		return
	_ui_cue("ui_confirm")

func _style() -> void:
	pause_panel.add_theme_stylebox_override("panel", MenuStyle.panel_style())
	settings_panel.add_theme_stylebox_override("panel", MenuStyle.panel_style())
	# The real title uses the logo TextureRect; the hand-built test
	# overlay still uses Labels — style whichever shape is present.
	var gt := get_node_or_null("Title/VBox/GameTitle")
	if gt is Label:
		MenuStyle.font_label(gt, 46, MenuStyle.GOLD, true)
	var tag := get_node_or_null("Title/VBox/Tagline")
	if tag is Label:
		MenuStyle.font_label(tag, 15, Color(0.75, 0.74, 0.80))
	var ctl := get_node_or_null("Title/VBox/Controls")
	if ctl is Label:
		MenuStyle.font_label(ctl, 12, MenuStyle.DIM)
	var pst := get_node_or_null("PressStart")
	if pst is Label:
		MenuStyle.font_label(pst, 13, MenuStyle.DIM)
	MenuStyle.font_label($Pause/VBox/PausedLabel, 32, MenuStyle.GOLD, true)
	MenuStyle.font_label($Pause/VBox/ControlsHead, 13, MenuStyle.GOLD)
	for b in [$Title/VBox/Play, $Title/VBox/SettingsBtn, $Pause/VBox/Resume,
			$Pause/VBox/SettingsBtn, $Pause/VBox/Restart]:
		MenuStyle.style_button(b)
	MenuStyle.amber_button($Title/VBox/Play)
	# Title buttons: a clean centered 300 px column, not full-width.
	for b in [$Title/VBox/Play, $Title/VBox/SettingsBtn]:
		b.custom_minimum_size.x = 300.0
		b.size_flags_horizontal = Control.SIZE_SHRINK_CENTER

## Raw pad polling fallback (throttled): on stacks where joypad
## button EVENTS never reach _input (some TV browsers), read the
## devices directly — Start (and only Start) starts/resumes, A
## presses the focused button, B backs out. The face buttons yield
## to _input: when it already handled a joypad button this frame,
## the fallback stays silent so nothing double-fires. Also drives
## the title's gamepad status line so a dead pad is visible.
func _process(delta: float) -> void:
	if not _active:
		return
	_pad_poll_t += delta
	if _pad_poll_t < 0.08:
		return
	_pad_poll_t = 0.0
	var mask: int = 0
	for dev in Input.get_connected_joypads():
		for b in 16:
			if Input.is_joy_button_pressed(dev, b):
				mask |= 1 << b
	var edges: int = mask & ~_pad_mask_prev
	_pad_mask_prev = mask
	if mask & (1 << JOY_BUTTON_START) == 0:
		_start_consumed = false
	if title_shown:
		var pads: Array = Input.get_connected_joypads()
		var txt: String = "GAMEPAD: NONE — PRESS ANY PAD BUTTON TO WAKE IT" \
				if pads.is_empty() else "GAMEPAD: " + Input.get_joy_name(pads[0])
		if txt != _pad_status_text:
			_pad_status_text = txt
			var lab: Label = get_node_or_null("Title/VBox/PadStatus") as Label
			if lab != null:
				lab.text = txt
				MenuStyle.font_label(lab, 12, MenuStyle.GOLD)
			# The big bottom line carries the same diagnosis in
			# plain words: no pad seen vs pad ready.
			var pst2 := get_node_or_null("PressStart") as Label
			if pst2 != null:
				pst2.text = "NO GAMEPAD SEEN — PRESS ANY PAD BUTTON TO WAKE IT · ENTER ALSO STARTS" \
						if pads.is_empty() else "PRESS START ON YOUR GAMEPAD — OR ENTER"
	_handle_pad_edges(edges)

## One tick of raw pad edges (bit b = joy button b). Extracted
## from _process so headless checks drive the exact same logic.
func _handle_pad_edges(edges: int) -> void:
	if edges == 0:
		return
	# Start only: no other button may pause/resume from the poll
	# (R3 is Lock-On in gameplay — it must never reach this branch).
	if edges & (1 << JOY_BUTTON_START) != 0 and not _start_consumed:
		_start_consumed = true
		if game_over_shown:
			if not settings_shown:
				_on_retry()
			return
		if title_shown:
			_on_play()
			return
		if pause_shown:
			_on_resume()
			return
		if not settings_shown:
			toggle_pause()
			return
	# Face buttons: only when _input did not already handle a
	# joypad button this frame. B is strictly back/resume; only A
	# confirms, and only A presses the focused button.
	if Engine.get_process_frames() == _joy_input_frame:
		return
	if edges & (1 << JOY_BUTTON_B) != 0:
		if settings_shown:
			_close_settings()
		elif pause_shown:
			_on_resume()
		return
	if (title_shown or pause_shown or settings_shown or game_over_shown) and edges & (1 << JOY_BUTTON_A) != 0:
		var f := get_viewport().gui_get_focus_owner()
		if f is BaseButton:
			(f as BaseButton).pressed.emit()

func _check_skip() -> void:
	var locked: bool = false
	var ps: Array = get_tree().get_nodes_in_group("player")
	if ps.size() > 0 and ps[0].input_locked_for_test:
		locked = true
	if DisplayServer.get_name() == "headless" or locked:
		visible = false
		return
	_active = true
	_show_title()

func _hud() -> CanvasLayer:
	return get_node_or_null("../HUD") as CanvasLayer

func _show_title() -> void:
	title_shown = true
	title_panel.visible = true
	var pst := get_node_or_null("PressStart")
	if pst != null:
		pst.visible = true
	# No HUD over the title art — it fades in when play starts.
	var hud := _hud()
	if hud != null:
		hud.visible = false
	get_tree().paused = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	$Title/VBox/Play.grab_focus()

func _on_play() -> void:
	title_shown = false
	title_panel.visible = false
	var pst := get_node_or_null("PressStart")
	if pst != null:
		pst.visible = false
	get_tree().paused = false
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	var hud := _hud()
	if hud != null:
		hud.visible = true
		# CanvasLayer has no modulate of its own — fade the
		# Control children in instead (the old code threw a
		# script error on every Play press).
		var tw := create_tween()
		for c in hud.get_children():
			if c is CanvasItem:
				(c as CanvasItem).modulate.a = 0.0
				tw.parallel().tween_property(c, "modulate:a", 1.0, 0.35)

func _input(event: InputEvent) -> void:
	if not _active:
		return
	if event is InputEventJoypadButton and not event.pressed \
			and event.button_index == JOY_BUTTON_START:
		_start_consumed = false
		return
	if event is InputEventJoypadButton and event.pressed:
		_joy_input_frame = Engine.get_process_frames()
		if event.button_index == JOY_BUTTON_START and _start_consumed:
			return
		if event.button_index == JOY_BUTTON_START:
			_start_consumed = true
			if title_shown:
				_on_play()
			elif not settings_shown:
				toggle_pause()
			return
		if event.button_index == JOY_BUTTON_A \
				and (title_shown or pause_shown or settings_shown):
			# Belt-and-braces confirm: nudge the focused button
			# directly (identical on desktop and WebGL2, where
			# ui_accept routing can miss). Handlers are idempotent.
			var f := get_viewport().gui_get_focus_owner()
			if f is BaseButton:
				(f as BaseButton).pressed.emit()
			return
		if event.button_index == JOY_BUTTON_B:
			if settings_shown:
				_close_settings()
			elif pause_shown:
				_on_resume()
			return
	if event.is_action_pressed("ui_cancel"):
		if settings_shown:
			_close_settings()
		elif not title_shown:
			toggle_pause()

func toggle_pause() -> void:
	if game_over_shown:
		return  # the FALLEN overlay owns the screen until RETRY
	if not get_tree().get_nodes_in_group("shrine_shop_open").is_empty():
		return  # the Shrine Offerings panel owns the pause right now
	if settings_shown:
		_close_settings()
		if _from_title:
			return
	if pause_shown:
		_on_resume()
		return
	pause_shown = true
	pause_panel.visible = true
	vignette.visible = true
	get_tree().paused = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	$Pause/VBox/Resume.grab_focus()

func _on_resume() -> void:
	_ui_cue("ui_back")
	pause_shown = false
	settings_shown = false
	pause_panel.visible = false
	settings_panel.visible = false
	vignette.visible = false
	get_tree().paused = false
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

func _open_settings(from_title: bool) -> void:
	_from_title = from_title
	_from_game_over = false
	settings_shown = true
	title_panel.visible = false
	pause_panel.visible = false
	settings_panel.visible = true
	vignette.visible = true
	settings_panel.open()

func _close_settings() -> void:
	_ui_cue("ui_back")
	settings_shown = false
	settings_panel.visible = false
	if _from_game_over:
		_from_game_over = false
		_go_panel.visible = true
		_go_retry.grab_focus()
	elif _from_title:
		title_panel.visible = true
		vignette.visible = false
		$Title/VBox/Play.grab_focus()
	else:
		pause_panel.visible = true
		$Pause/VBox/Resume.grab_focus()

func _on_restart() -> void:
	get_tree().paused = false
	get_tree().reload_current_scene()

## --- Game over (Stage Lives): FALLEN — STAGE FAILED ------------
## Built in code like the settings panel; shown when the player's
## game_over fires at 0 lives. Saves are never deleted — RETRY
## simply reloads the stage with fresh lives.

func _build_game_over() -> void:
	_go_panel = PanelContainer.new()
	_go_panel.name = "GameOver"
	_go_panel.set_anchors_preset(Control.PRESET_CENTER)
	_go_panel.anchor_left = 0.5
	_go_panel.anchor_top = 0.5
	_go_panel.anchor_right = 0.5
	_go_panel.anchor_bottom = 0.5
	_go_panel.offset_left = -300.0
	_go_panel.offset_top = -180.0
	_go_panel.offset_right = 300.0
	_go_panel.offset_bottom = 180.0
	_go_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_go_panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	_go_panel.add_theme_stylebox_override("panel", MenuStyle.panel_style())
	var vb := VBoxContainer.new()
	vb.alignment = BoxContainer.ALIGNMENT_CENTER
	vb.add_theme_constant_override("separation", 14)
	_go_panel.add_child(vb)
	var head := Label.new()
	head.text = "FALLEN — STAGE FAILED"
	head.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	MenuStyle.font_label(head, 30, Color(1.0, 0.45, 0.25), true)
	vb.add_child(head)
	_go_stats = Label.new()
	_go_stats.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	MenuStyle.font_label(_go_stats, 15, Color(0.85, 0.84, 0.90))
	vb.add_child(_go_stats)
	_go_retry = Button.new()
	_go_retry.text = "RETRY STAGE"
	MenuStyle.style_button(_go_retry)
	_go_retry.custom_minimum_size.x = 300.0
	_go_retry.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_go_retry.pressed.connect(_on_retry)
	vb.add_child(_go_retry)
	var sb := Button.new()
	sb.text = "SETTINGS"
	MenuStyle.style_button(sb)
	sb.custom_minimum_size.x = 300.0
	sb.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	sb.pressed.connect(_open_settings_go)
	vb.add_child(sb)
	_go_panel.visible = false
	add_child(_go_panel)

func _hook_player() -> void:
	var ps: Array = get_tree().get_nodes_in_group("player")
	if ps.size() > 0:
		_player_ref = ps[0]
		if _player_ref.has_signal("game_over"):
			_player_ref.game_over.connect(_on_game_over)

func _on_game_over() -> void:
	if not _active or game_over_shown:
		return
	game_over_shown = true
	if _player_ref != null:
		var rc: int = _player_ref.relics.count() if _player_ref.relics != null else 0
		_go_stats.text = "GOLD BANKED %d · SPIRITS %d · RELICS %d/3" % [
			_player_ref.banked_gold, _player_ref.spirits, rc]
	_go_panel.visible = true
	vignette.visible = true
	get_tree().paused = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_go_retry.grab_focus()

func _on_retry() -> void:
	game_over_shown = false
	get_tree().paused = false
	get_tree().reload_current_scene()

func _open_settings_go() -> void:
	_from_title = false
	_from_game_over = true
	settings_shown = true
	_go_panel.visible = false
	settings_panel.visible = true
	vignette.visible = true
	settings_panel.open()
