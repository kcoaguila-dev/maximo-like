class_name DebugObserver
extends Node
## Debug Mode's watcher (docs/AI_DEBUG.md): owns the cue/event
## log and produces the panel's readout text. It only reads
## public state and connects to signals that already exist —
## AudioManager.cue_log via its group, the player's combat
## signals via the "player" group — so no gameplay script is
## edited or even aware of it.

var log := DebugCueLog.new()
var _hooked_player: Object = null

func poll() -> void:
	log.poll_audio(get_tree())

func _player() -> Node:
	return get_tree().get_first_node_in_group("player") if get_tree() else null

func readout_text(fly_active: bool) -> String:
	var p := _player()
	if p == null:
		return "player: — (no player in scene)"
	_hook_player(p)
	var body := p as CharacterBody3D
	var pos := body.global_position
	var vel := body.velocity
	var fsm: Object = p.get("fsm")
	var st := "?"
	if fsm != null and fsm.get("current_name") != null:
		st = str(fsm.get("current_name"))
	var txt := "pos  (%.1f, %.1f, %.1f)\nvel  (%.1f, %.1f, %.1f)  |v| %.1f\ngrounded %s · state %s · fly %s" % [
		pos.x, pos.y, pos.z, vel.x, vel.y, vel.z, vel.length(),
		str(body.is_on_floor()), st, str(fly_active)]
	var best: Node = null
	var bd := 1.0e9
	for e in get_tree().get_nodes_in_group("enemies"):
		if not is_instance_valid(e):
			continue
		var d := pos.distance_to((e as Node3D).global_position)
		if d < bd:
			bd = d
			best = e
	if best != null:
		txt += "\nnearest  %s · %s · %.1f m · hp %s" % [
			enemy_name(best), enemy_state(best), bd, str(best.get("hp"))]
	else:
		txt += "\nnearest  —"
	return txt

static func enemy_name(e: Node) -> String:
	var path := e.scene_file_path
	if path != "":
		return path.get_file().get_basename()
	return e.name

## Derived from the same public properties tools/ai_inspect.gd
## reads; anything missing reads as "active" rather than faked.
static func enemy_state(e: Node) -> String:
	var hp: Variant = e.get("hp")
	if bool(e.get("dead")) or (hp != null and int(hp) <= 0):
		return "dead"
	var w: Variant = e.get("windup")
	if w != null and float(w) >= 0.0:
		return "windup"
	var s: Variant = e.get("stagger")
	if s != null and float(s) > 0.0:
		return "staggered"
	return "active"

## Player combat signals -> log entries, connected lazily once
## per player instance.
func _hook_player(p: Object) -> void:
	if _hooked_player == p:
		return
	_hooked_player = p
	if p.has_signal("hit_landed"):
		p.connect("hit_landed", _on_hit_landed)
	if p.has_signal("parry_landed"):
		p.connect("parry_landed", func(_pos: Vector3) -> void: log.push("evt parry"))
	if p.has_signal("shield_blocked"):
		p.connect("shield_blocked", _on_shield_blocked)
	if p.has_signal("plunge_bounced"):
		p.connect("plunge_bounced", func(_pos: Vector3) -> void: log.push("evt plunge bounce"))
	if p.has_signal("died"):
		p.connect("died", func() -> void: log.push("evt player died"))
	if p.has_signal("gate_key_acquired"):
		p.connect("gate_key_acquired", func() -> void: log.push("evt gate key acquired"))

func _on_hit_landed(_pos: Vector3, heavy: bool, is_plunge: bool) -> void:
	log.push("evt hit landed (heavy)" if heavy else
			"evt hit landed (plunge)" if is_plunge else "evt hit landed")

func _on_shield_blocked(_pos: Vector3, broken: bool) -> void:
	log.push("evt shield BROKEN" if broken else "evt shield blocked")
