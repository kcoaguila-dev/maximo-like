class_name DebugPanel
extends PanelContainer
## Debug Mode's control panel (docs/AI_DEBUG.md): fly/noclip,
## enemy spawner, time controls, live readouts, and the cue/event
## log. Built by DebugOverlay only when dev mode turns on, so in
## normal play it costs nothing and captures no input. Buttons are
## mouse-clickable and keyboard-focusable (Tab + Enter) alike.
## Observation (readouts + log) lives in debug_observer.gd; the
## panel only wires controls to actions. Everything drives the
## game through public state — gameplay scripts are never edited
## for the panel.

const DebugObserverScript := preload("res://src/debug/debug_observer.gd")

const ENEMY_SCENES := {
	"skeleton": "res://src/entities/enemies/crypt_skeleton.tscn",
	"boneguard": "res://src/entities/enemies/shielded_boneguard.tscn",
	"spitter": "res://src/entities/enemies/grave_spitter.tscn",
	"captain": "res://src/entities/enemies/crypt_captain.tscn",
	"warden": "res://src/entities/enemies/bell_tower_warden.tscn",
}
const ENEMY_LABELS := {
	"skeleton": "Skeleton", "boneguard": "Boneguard",
	"spitter": "Spitter",
	"captain": "Crypt Captain", "warden": "Bell Tower Warden",
}

## Stage-select warps (Kazuo, 2026-12-01: "in debug mode to
## be able to select the stage so its easier to do testing.
## thats how senior game devs do right"). One tap drops the
## knight on vetted floor in each zone; fall_peak_y is reset
## to the drop height so the lethal-fall rule never bills a
## warp as a fall. The Catacombs warp lands on the lockdown
## trigger on purpose — it is the fastest way to test it.
const WARPS := {
	"courtyard": ["Courtyard", Vector3(-38, 0.6, 20)],
	"graves": ["Graves", Vector3(-30, 3.0, -14)],
	"bog": ["Bog Shore", Vector3(5.5, 2.5, -13.5)],
	"terrace": ["Terrace", Vector3(30, 6.2, -28)],
	"catacombs": ["Catacombs", Vector3(30, 7.0, -62)],
	"exit": ["Exit Arch", Vector3(44, 7.0, -56)],
	"gorge": ["Gorge Deck", Vector3(56, 9.4, -64.6)],
	"summit": ["Summit", Vector3(62, 10.6, -76)],
}

var _fly: DebugFly = null
var _observer: DebugObserver
var _readout: Label
var _log_label: Label
var _fly_btn: CheckButton
var _pause_btn: CheckButton
var _refresh := 0.0

func bind_fly(fly: DebugFly) -> void:
	_fly = fly
	if _fly_btn != null:
		_fly_btn.button_pressed = fly.active

func _ready() -> void:
	_observer = DebugObserverScript.new()
	add_child(_observer)
	anchor_left = 1.0
	anchor_right = 1.0
	offset_left = -396
	offset_right = -8
	offset_top = 8
	offset_bottom = 8
	custom_minimum_size = Vector2(388, 0)
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(0, 0, 0, 0.72)
	bg.corner_radius_top_left = 6
	bg.corner_radius_top_right = 6
	bg.corner_radius_bottom_left = 6
	bg.corner_radius_bottom_right = 6
	bg.content_margin_left = 10
	bg.content_margin_right = 10
	bg.content_margin_top = 8
	bg.content_margin_bottom = 8
	add_theme_stylebox_override("panel", bg)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 6)
	add_child(box)
	box.add_child(_label("DEBUG MODE", 15))
	var row := HBoxContainer.new()
	box.add_child(row)
	_fly_btn = CheckButton.new()
	_fly_btn.text = "Fly / Noclip"
	_fly_btn.toggled.connect(func(on: bool) -> void:
		if _fly != null:
			_fly.set_fly(on)
			_observer.log.push("fly on" if on else "fly off"))
	row.add_child(_fly_btn)
	_pause_btn = CheckButton.new()
	_pause_btn.text = "Pause"
	_pause_btn.toggled.connect(func(on: bool) -> void: set_paused(on))
	row.add_child(_pause_btn)
	for s in [0.25, 0.5, 1.0, 2.0]:
		var b := Button.new()
		b.text = "x%s" % str(s)
		b.pressed.connect(func() -> void: set_time_scale(s))
		row.add_child(b)
	box.add_child(_label("Spawn (4 m ahead):", 13))
	var grid := GridContainer.new()
	grid.columns = 3
	box.add_child(grid)
	for kind in ENEMY_SCENES:
		var b := Button.new()
		b.text = ENEMY_LABELS[kind]
		b.pressed.connect(func() -> void: spawn_enemy(kind))
		grid.add_child(b)
	box.add_child(_label("Warp to:", 13))
	var wgrid := GridContainer.new()
	wgrid.columns = 3
	box.add_child(wgrid)
	for key in WARPS:
		var b := Button.new()
		b.text = WARPS[key][0]
		var pos: Vector3 = WARPS[key][1]
		b.pressed.connect(func() -> void: warp_to(pos))
		wgrid.add_child(b)
	_readout = _label("", 13)
	box.add_child(_readout)
	box.add_child(_label("— LOG (audio cues + events) —", 12))
	_log_label = _label("", 12)
	box.add_child(_log_label)
	_observer.log.push("debug panel open")

func warp_to(pos: Vector3) -> void:
	var p := get_tree().get_first_node_in_group("player") as Node3D
	if p == null:
		return
	p.global_position = pos
	p.set("velocity", Vector3.ZERO)
	p.set("fall_peak_y", pos.y)
	_observer.log.push("warp -> " + str(pos))

func _label(text: String, size: int) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", Color(1, 1, 1))
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return l

func _process(delta: float) -> void:
	if not visible:
		return
	_refresh += delta
	if _refresh < 0.15:
		return
	_refresh = 0.0
	_observer.poll()
	_readout.text = _observer.readout_text(_fly != null and _fly.active)
	_log_label.text = _observer.log.text()
	if _fly_btn != null and _fly != null:
		_fly_btn.set_pressed_no_signal(_fly.active)
	if _pause_btn != null:
		_pause_btn.set_pressed_no_signal(get_tree().paused)

# --- Actions (also the probe's API, via DebugOverlay) ---

func set_time_scale(v: float) -> void:
	Engine.time_scale = v
	_observer.log.push("time_scale %s" % str(v))

func set_paused(on: bool) -> void:
	get_tree().paused = on
	if _pause_btn != null:
		_pause_btn.set_pressed_no_signal(on)
	_observer.log.push("paused" if on else "resumed")

func spawn_enemy(kind: String) -> Node:
	if not ENEMY_SCENES.has(kind):
		return null
	var p := get_tree().get_first_node_in_group("player") if get_tree() else null
	if p == null:
		return null
	var sc: PackedScene = load(ENEMY_SCENES[kind])
	if sc == null:
		return null
	var e := sc.instantiate()
	p.get_parent().add_child(e)
	var fwd := Vector3.FORWARD
	var bp := p.get_node_or_null("BodyPivot") as Node3D
	if bp != null:
		fwd = -bp.global_transform.basis.z
	fwd.y = 0.0
	if fwd.length() < 0.01:
		fwd = Vector3.FORWARD
	(e as Node3D).global_position = (p as Node3D).global_position \
			+ fwd.normalized() * 4.0 + Vector3(0, 0.5, 0)
	_observer.log.push("spawn " + kind)
	return e
