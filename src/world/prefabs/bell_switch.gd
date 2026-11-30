class_name BellSwitch
extends StaticBody3D
signal rung(switch_node)
## A strikeable bell that rings exactly once. Plunge-gated bells
## (requires_plunge) ignore sword and thrown-shield hits — only a
## downward plunge rings them. Groups: "breakable" (PlayerCombat and
## ShieldBoomerang hit queries) and "switch" (SealedGate linking).
## On ring: turns glowing gold and plays the bell chime cue.

@export var requires_plunge: bool = false

var has_rung: bool = false

@onready var bell_mesh: MeshInstance3D = $Bell

var _pulse_mat: StandardMaterial3D = null

func _ready() -> void:
	add_to_group("breakable")
	add_to_group("switch")
	# An un-rung bell breathes a soft bronze glow - a switch you
	# are meant to find should catch the eye from across the
	# terrace (Kazuo walked past both bells without seeing them).
	if bell_mesh.material_override is StandardMaterial3D:
		_pulse_mat = (bell_mesh.material_override as StandardMaterial3D).duplicate() as StandardMaterial3D
		_pulse_mat.emission_enabled = true
		_pulse_mat.emission = Color(0.85, 0.55, 0.18)
		_pulse_mat.emission_energy_multiplier = 0.3
		bell_mesh.material_override = _pulse_mat

func _process(_delta: float) -> void:
	if _pulse_mat != null and not has_rung:
		var t: float = Time.get_ticks_msec() / 1000.0
		_pulse_mat.emission_energy_multiplier = 0.35 + 0.3 * (0.5 + 0.5 * sin(t * 2.2))

func take_hit(damage: int, attacker_pos: Vector3, opts: Dictionary = {}) -> bool:
	if has_rung or damage <= 0:
		return false
	# Designed exception (Phase C): an IGNITED shield disc rings
	# even a plunge bell — fire carries the strike the steel
	# cannot. A plain disc still refuses like any wrong tool.
	if requires_plunge and not bool(opts.get("plunge", false)) \
			and not bool(opts.get("ignited", false)):
		_refuse()
		return false
	has_rung = true
	_glow_gold()
	_chime()
	rung.emit(self)
	return true

## Wrong-tool feedback: a sword strike on a plunge bell clangs
## dully and wobbles the bell instead of silently doing nothing
## (which read as "broken"). The inscription on the gate names
## the plunge; this makes the bell itself say "wrong tool".
func _refuse() -> void:
	if not is_inside_tree():
		return
	var am = get_tree().get_first_node_in_group("audio_manager")
	if am and am.has_method("play"):
		am.play("shield_clang", 0.55)
	if bell_mesh:
		var tw := create_tween()
		tw.tween_property(bell_mesh, "rotation:z", 0.22, 0.07)
		tw.tween_property(bell_mesh, "rotation:z", -0.16, 0.09)
		tw.tween_property(bell_mesh, "rotation:z", 0.0, 0.09)

func _glow_gold() -> void:
	if bell_mesh and bell_mesh.material_override:
		var m: StandardMaterial3D = bell_mesh.material_override.duplicate()
		m.albedo_color = Color(0.95, 0.78, 0.3)
		m.emission_enabled = true
		m.emission = Color(1.0, 0.8, 0.3)
		m.emission_energy_multiplier = 1.4
		bell_mesh.material_override = m

func _chime() -> void:
	var am = get_tree().get_first_node_in_group("audio_manager")
	if am and am.has_method("play"):
		am.play("bell_chime")
