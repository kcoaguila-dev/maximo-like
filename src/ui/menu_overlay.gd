class_name MenuOverlay
extends CanvasLayer
## Title + pause overlay for Stage 1 (web/demo glue). Shows the title
## over the live moonlit scene and pauses until Click to Play captures
## the mouse; Esc toggles the pause menu. Automated runs skip it
## entirely — headless display or player.input_locked_for_test — so
## tests, the bot, and captures never meet a paused tree.

var title_shown: bool = false
var pause_shown: bool = false
var _active: bool = false

@onready var title_panel: PanelContainer = $Title
@onready var pause_panel: PanelContainer = $Pause

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	layer = 10
	$Title/VBox/Play.pressed.connect(_on_play)
	$Pause/VBox/Resume.pressed.connect(_on_resume)
	$Pause/VBox/Restart.pressed.connect(_on_restart)
	_check_skip.call_deferred()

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

func _show_title() -> void:
	title_shown = true
	title_panel.visible = true
	get_tree().paused = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

func _on_play() -> void:
	title_shown = false
	title_panel.visible = false
	get_tree().paused = false
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

func _input(event: InputEvent) -> void:
	if not _active or title_shown:
		return
	if event.is_action_pressed("ui_cancel"):
		toggle_pause()

func toggle_pause() -> void:
	if pause_shown:
		_on_resume()
		return
	pause_shown = true
	pause_panel.visible = true
	get_tree().paused = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

func _on_resume() -> void:
	pause_shown = false
	pause_panel.visible = false
	get_tree().paused = false
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

func _on_restart() -> void:
	get_tree().paused = false
	get_tree().reload_current_scene()
