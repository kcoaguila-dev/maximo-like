extends CanvasLayer
## DebugOverlay (autoload) — the host layer of Debug Mode.
##
## Two tiers, both inert in normal play:
## - FPS readout (FPS / frame ms / draw calls / primitives):
##   shown by ?fps=1 or ?dev=1 in the page URL, --fps or --dev on
##   the command line, or F9.
## - The full Debug Mode panel (fly/noclip, enemy spawner, time
##   controls, readouts, cue log — src/debug/debug_panel.gd):
##   shown by ?dev=1 / --dev, or F9 from an off state. The plain
##   ?fps=1 mode never builds the panel; F9 there only toggles
##   the readout. See docs/AI_DEBUG.md.
##
## The overlay runs PROCESS_MODE_ALWAYS so the panel stays
## responsive while its own Pause button holds the tree.

const DebugPanelScript := preload("res://src/debug/debug_panel.gd")
const DebugFlyScript := preload("res://src/debug/debug_fly.gd")

var _label: Label
var _panel: DebugPanel = null
var _fly: DebugFly = null
var _readout_on := false
var _dev_on := false
var _fps_startup := false
var _accum := 0.0

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	layer = 128
	_label = Label.new()
	_label.position = Vector2(10, 8)
	_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_label.add_theme_font_size_override("font_size", 14)
	_label.add_theme_color_override("font_color", Color(1, 1, 1))
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(0, 0, 0, 0.55)
	bg.corner_radius_top_left = 4
	bg.corner_radius_top_right = 4
	bg.corner_radius_bottom_left = 4
	bg.corner_radius_bottom_right = 4
	bg.content_margin_left = 8
	bg.content_margin_right = 8
	bg.content_margin_top = 4
	bg.content_margin_bottom = 4
	_label.add_theme_stylebox_override("normal", bg)
	_label.visible = false
	add_child(_label)
	var mode := _startup_mode()
	_fps_startup = mode == 1
	_readout_on = mode >= 1
	_dev_on = mode == 2
	if _dev_on:
		_ensure_panel()
	_apply()

## 0 = off, 1 = fps readout only, 2 = full dev mode.
func _startup_mode() -> int:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	if args.has("--dev"):
		return 2
	if args.has("--fps"):
		return 1
	if OS.has_feature("web"):
		var js: Object = Engine.get_singleton("JavaScriptBridge")
		if js != null:
			for key: String in ["dev", "fps"]:
				var expr := "new URLSearchParams(window.location.search).get('" + key + "')"
				var v: Variant = js.eval(expr)
				if v != null and str(v) != "" and str(v) != "0":
					return 2 if key == "dev" else 1
	return 0

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey:
		var k := event as InputEventKey
		if k.pressed and not k.echo and k.keycode == KEY_F9:
			if _dev_on:
				set_dev(false)
				_readout_on = false
			elif _fps_startup:
				set_readout(not _readout_on)
			else:
				set_dev(true)
			_apply()

## Lazily built on first dev activation: zero cost before that.
func _ensure_panel() -> void:
	if _panel != null:
		return
	_fly = DebugFlyScript.new()
	add_child(_fly)
	_panel = DebugPanelScript.new()
	_panel.bind_fly(_fly)
	add_child(_panel)

func _apply() -> void:
	if _label != null:
		_label.visible = _readout_on
	if _panel != null:
		_panel.visible = _dev_on
		_panel.set_process(_dev_on)
	set_process(_readout_on)
	if _dev_on:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

# --- Public hooks (panel, probe, future Debug Mode callers) ---

func set_readout(on: bool) -> void:
	_readout_on = on
	_apply()

func readout_visible() -> bool:
	return _readout_on

func set_dev(on: bool) -> void:
	_dev_on = on
	if on:
		_ensure_panel()
		_readout_on = true
	elif _fly != null and _fly.active:
		_fly.set_fly(false)
	_apply()

func dev_active() -> bool:
	return _dev_on

func set_fly(on: bool) -> void:
	if on:
		set_dev(true)
	if _fly != null:
		_fly.set_fly(on)

func fly_active() -> bool:
	return _fly != null and _fly.active

func spawn_enemy(kind: String) -> Node:
	set_dev(true)
	return _panel.spawn_enemy(kind) if _panel != null else null

func set_time_scale(v: float) -> void:
	if _panel != null:
		_panel.set_time_scale(v)
	else:
		Engine.time_scale = v

func set_paused(on: bool) -> void:
	if _panel != null:
		_panel.set_paused(on)
	else:
		get_tree().paused = on

func _process(delta: float) -> void:
	_accum += delta
	if _accum < 0.25:
		return
	_accum = 0.0
	var fps := Engine.get_frames_per_second()
	var ms := 0.0
	if fps > 0:
		ms = 1000.0 / float(fps)
	var draws := int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
	var prims := int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME))
	_label.text = "FPS %d  ·  %.1f ms\n%d draws  ·  %dk prims" % [fps, ms, draws, prims / 1000]
