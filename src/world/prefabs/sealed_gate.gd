class_name SealedGate
extends StaticBody3D
signal opened
## Iron portcullis sealing the way to the Bell-Tower Summit.
## Part 2 rule (require_key = true, the Stage 1 default): the
## terrace bells no longer open it — the Crypt Captain on the
## gate approach holds the Belfry Key, and a knight carrying
## it (has_gate_key) unlocks the gate by approaching. The
## legacy bell rule survives behind require_key = false: every
## BellSwitch in the "switch" group must ring. Either way, on
## unlock the collision drops at once and the bars slide up
## 4 m — the way is passable while it rises. Switch linking is
## deferred one frame so sibling bells have joined their
## groups regardless of scene order.

@export var require_key: bool = true

var rung_count: int = 0
var total_switches: int = 0
var unlocked: bool = false
var start_y: float = 0.0
var rise: float = 0.0

@onready var shape_node: CollisionShape3D = $Collision

func _ready() -> void:
	start_y = global_position.y
	if not require_key:
		_link_switches.call_deferred()

func _link_switches() -> void:
	var switches: Array = get_tree().get_nodes_in_group("switch")
	total_switches = switches.size()
	for s in switches:
		if not s.rung.is_connected(_on_switch_rung):
			s.rung.connect(_on_switch_rung)

func _on_switch_rung(_switch_node) -> void:
	rung_count += 1
	if total_switches > 0 and rung_count >= total_switches and not unlocked:
		_unlock()

func _unlock() -> void:
	unlocked = true
	shape_node.disabled = true
	opened.emit()

## Key rule: the gate reads the knight's key on approach and
## answers with the unlock banner + chime (the CLAIMED banner
## rode the key pickup itself; this is the gate's own reply).
func _try_key_unlock(p) -> void:
	if p.get("has_gate_key") != true:
		return
	_unlock()
	var hud = get_tree().get_first_node_in_group("hud")
	if hud and hud.has_method("show_banner"):
		hud.show_banner("BELFRY GATE UNLOCKED", "THE WAY TO THE SUMMIT OPENS")
	var am = get_tree().get_first_node_in_group("audio_manager")
	if am and am.has_method("play"):
		am.play("bell_chime", 0.9)

var _prompt_on: bool = false
var _key_prompt_on: bool = false

func _physics_process(delta: float) -> void:
	if unlocked and rise < 4.0:
		rise = minf(rise + delta * 1.6, 4.0)
		global_position.y = start_y + rise
	_update_prompt()

## Teaching, in the HUD (the shrine pattern): while the
## player stands before the locked gate it says what opens
## it. Key mode raises the HUD's dedicated key element (key
## glyph + BELFRY KEY REQUIRED + who holds it); bell mode
## uses the plain context-prompt line. A floating billboard
## inscription was tried first and looked awful - huge,
## clipped, mid-air.
func _update_prompt() -> void:
	var near: bool = false
	var p = null
	if not unlocked:
		var ps: Array = get_tree().get_nodes_in_group("player")
		if ps.size() > 0:
			p = ps[0]
			near = global_position.distance_to((p as Node3D).global_position) < 5.0
	if require_key and near and p != null:
		_try_key_unlock(p)
		near = not unlocked
	if require_key:
		if near == _key_prompt_on:
			return
		_key_prompt_on = near
		var khud = get_tree().get_first_node_in_group("hud")
		if khud and khud.has_method("set_key_prompt"):
			khud.set_key_prompt(near)
		return
	if near == _prompt_on:
		return
	_prompt_on = near
	var hud = get_tree().get_first_node_in_group("hud")
	if hud and hud.has_method("set_interact_prompt"):
		hud.set_interact_prompt(_prompt_text() if near else "")

func _prompt_text() -> String:
	if require_key:
		return "THE GATE IS SEALED - DEFEAT THE CRYPT CAPTAIN FOR THE KEY"
	return "THE GATE IS SEALED - RING BOTH BELLS ON THIS TERRACE\nONE BY SWORD · ONE BY PLUNGE FROM ABOVE"

func is_open() -> bool:
	return unlocked and rise >= 4.0
