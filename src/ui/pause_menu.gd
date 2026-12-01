class_name PauseMenu
extends RefCounted
## Pause menu + settings coordination (Phase E split of
## menu_overlay.gd): toggling pause, resuming, opening and
## closing the shared Settings panel from title / pause /
## game-over, and stage restart. Static helpers taking the
## MenuOverlay coordinator, which keeps the screen-state
## vars and the input routing.

static func toggle_pause(o) -> void:
	if o.game_over_shown:
		return  # the FALLEN overlay owns the screen until RETRY
	if not o.get_tree().get_nodes_in_group("shrine_shop_open").is_empty():
		return  # the Shrine Offerings panel owns the pause right now
	if o.settings_shown:
		close_settings(o)
		if o._from_title:
			return
	if o.pause_shown:
		resume(o)
		return
	o.pause_shown = true
	o.pause_panel.visible = true
	o.vignette.visible = true
	o.get_tree().paused = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	o.get_node("Pause/VBox/Resume").grab_focus()

static func resume(o) -> void:
	o._ui_cue("ui_back")
	o.pause_shown = false
	o.settings_shown = false
	o.pause_panel.visible = false
	o.settings_panel.visible = false
	o.vignette.visible = false
	o.get_tree().paused = false
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

static func open_settings(o, from_title: bool) -> void:
	o._from_title = from_title
	o._from_game_over = false
	o.settings_shown = true
	o.title_panel.visible = false
	o.pause_panel.visible = false
	o.settings_panel.visible = true
	o.vignette.visible = true
	o.settings_panel.open()

static func close_settings(o) -> void:
	o._ui_cue("ui_back")
	o.settings_shown = false
	o.settings_panel.visible = false
	if o._from_game_over:
		o._from_game_over = false
		o.game_over.panel.visible = true
		o.game_over.retry_btn.grab_focus()
	elif o._from_title:
		o.title_panel.visible = true
		o.vignette.visible = false
		o.get_node("Title/VBox/Play").grab_focus()
	else:
		o.pause_panel.visible = true
		o.get_node("Pause/VBox/Resume").grab_focus()

static func restart(o) -> void:
	o.get_tree().paused = false
	TitleScreen.after_reload = true
	o.get_tree().reload_current_scene()
