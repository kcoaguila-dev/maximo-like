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
var game_over: GameOverOverlay = GameOverOverlay.new()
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
var _title_pause_token: int = 0
var _joy_input_frame: int = -1

@onready var title_panel: PanelContainer = $Title
@onready var pause_panel: PanelContainer = $Pause
@onready var settings_panel: PanelContainer = $Settings
@onready var vignette: ColorRect = $Vignette
static var _ui_actions_ready: bool = false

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
		TitleScreen.update_pad_status(self)
	_handle_pad_edges(edges)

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

# --- Screen delegators (title_screen.gd / pause_menu.gd /
# game_over_overlay.gd hold the behavior; the state vars and
# input routing stay here) ---
func _show_title() -> void: TitleScreen.show_title(self)

## Pause for the title, a few frames late. After
## reload_current_scene the new scene's deferred calls can
## run before its first _process — pausing there froze the
## title backdrop with the camera still collapsed inside the
## player model (web build; the desktop flow usually gets a
## frame in first). Let the rig settle, then freeze. The
## token + title_shown guard keep a fast PLAY press from
## being paused over.
func _pause_for_title() -> void:
	_title_pause_token += 1
	var token: int = _title_pause_token
	for i in 3:
		await get_tree().process_frame
		if token != _title_pause_token or not title_shown:
			return
	get_tree().paused = true
func _on_play() -> void: TitleScreen.on_play(self)
func toggle_pause() -> void: PauseMenu.toggle_pause(self)
func _on_resume() -> void: PauseMenu.resume(self)
func _open_settings(from_title: bool) -> void: PauseMenu.open_settings(self, from_title)
func _close_settings() -> void: PauseMenu.close_settings(self)
func _on_restart() -> void: PauseMenu.restart(self)
func _build_game_over() -> void: game_over.build(self)
func _on_game_over() -> void: game_over.show(self)
func _on_retry() -> void: game_over.retry(self)
func _open_settings_go() -> void: game_over.open_settings_go(self)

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

func _hook_player() -> void:
	var ps: Array = get_tree().get_nodes_in_group("player")
	if ps.size() > 0:
		_player_ref = ps[0]
		if _player_ref.has_signal("game_over"):
			_player_ref.game_over.connect(_on_game_over)
