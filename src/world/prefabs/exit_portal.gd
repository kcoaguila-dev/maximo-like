class_name ExitPortal
extends Area3D
signal portal_entered
## The Exit Portal behind the Bell-Tower Warden. Maximo rule
## (Kazuo, 2026-12-02): the portal is SEALED while any foe
## lives within CLEAR_RADIUS of it — clear the arena (the
## Warden and his deck guard) and it flares open with a chime,
## a light surge and rising motes. The state must read at a
## glance: dormant = dim disc, dark ring, slow pulse; open =
## bright disc, violet-lit ring, motes, steady breathing glow.
## A player walking into an ACTIVE portal ends the stage.

const CLEAR_RADIUS := 14.0
const PROMPT_RADIUS := 4.5

var active: bool = false
var _prompt_key: String = ""
var _t: float = 0.0
var _flare: float = 0.0
var _gate_acc: float = 0.0
var _foes_cached: int = -1
var _seal_acc: float = 1.0
var _seal_dirty: bool = true
var _disc_mat: StandardMaterial3D = null
var _ring_mat: StandardMaterial3D = null
var _base_mat: StandardMaterial3D = null
var _disc_base_scale: Vector3 = Vector3.ONE

@onready var disc: MeshInstance3D = $Disc
@onready var ring: MeshInstance3D = $Ring
@onready var base: MeshInstance3D = $Base
@onready var glow: OmniLight3D = $Glow
@onready var motes: CPUParticles3D = $Motes

func _ready() -> void:
	body_entered.connect(_on_body_entered)
	_disc_base_scale = disc.scale
	_set_visuals()
	# A death anywhere flags an immediate seal recheck
	# (see _physics_process) instead of waiting out the
	# throttle — the flare should greet the killing blow.
	for e in get_tree().get_nodes_in_group("enemies"):
		if e.has_signal("died"):
			e.died.connect(_on_foe_died)

func _on_foe_died(_e = null) -> void:
	_seal_dirty = true

## Living foes inside the seal radius. Death removes an enemy
## from the "enemies" group, so group membership IS the alive
## test — no hp bookkeeping needed here.
func foes_in_radius() -> Array:
	var out: Array = []
	for e in get_tree().get_nodes_in_group("enemies"):
		if (e as Node3D).global_position.distance_to(
				global_position) <= CLEAR_RADIUS:
			out.append(e)
	return out

func foes_remaining() -> int:
	return foes_in_radius().size()

func activate() -> void:
	if active:
		return
	active = true
	_flare = 1.0
	_prompt_key = ""
	_set_prompt("")
	_set_visuals()
	get_tree().call_group("audio_manager", "play", "bell_chime")

func _physics_process(delta: float) -> void:
	if active:
		return
	# Throttled seal check (2026-12-02): the full group
	# scan used to run — and allocate its Array — on every
	# physics tick from frame 0, while the player was
	# across the map. It now runs at 4 Hz, with two fast
	# paths that keep the behaviour identical where it
	# matters: any enemy death flags an immediate recheck,
	# and once the player is near the arena (CLEAR_RADIUS
	# + 4) the scan runs every tick, so the flare still
	# greets the killing blow.
	_seal_acc += delta
	var near := false
	var ps: Array = get_tree().get_nodes_in_group("player")
	if ps.size() > 0:
		near = (ps[0] as Node3D).global_position.distance_to(
				global_position) <= CLEAR_RADIUS + 4.0
	if _seal_dirty or near or _seal_acc >= 0.25:
		_seal_dirty = false
		_seal_acc = 0.0
		_foes_cached = foes_remaining()
		if _foes_cached == 0:
			activate()
			return
	_update_prompt()

## Teaching, same pattern as the sealed gate and the buried
## chests: the portal's rule was invisible — Kazuo stood at
## the goal on 2026-12-01 and the game "didn't end", with
## nothing saying why. Standing near the sealed portal gives
## the order in plain words (Kazuo's wording, 2026-12-02):
## kill all the enemies nearby, with the live count.
func _update_prompt() -> void:
	var key := ""
	var ps: Array = get_tree().get_nodes_in_group("player")
	if ps.size() > 0:
		var d: Vector3 = (ps[0] as Node3D).global_position \
			- global_position
		if Vector2(d.x, d.z).length() < PROMPT_RADIUS \
				and absf(d.y) < 2.5:
			# The prompt radius sits well inside the
			# fast-path radius, so the cached count was
			# refreshed on this very tick.
			if _foes_cached < 0:
				_foes_cached = foes_remaining()
			key = "foes:%d" % _foes_cached
	if key == _prompt_key:
		return
	_prompt_key = key
	if key == "":
		_set_prompt("")
	else:
		var n: int = int(key.trim_prefix("foes:"))
		_set_prompt("EXIT PORTAL — SEALED · KILL ALL THE "
			+ "ENEMIES NEARBY (%d LEFT)" % n)

func _set_prompt(text: String) -> void:
	var hud = get_tree().get_first_node_in_group("hud")
	if hud and hud.has_method("set_interact_prompt"):
		hud.set_interact_prompt(text)

func _process(delta: float) -> void:
	_t += delta
	if _flare > 0.0:
		_flare = maxf(0.0, _flare - delta / 1.4)
	if _disc_mat == null:
		return
	var surge: float = sin(_flare * PI) if _flare > 0.0 else 0.0
	if active:
		_disc_mat.emission_energy_multiplier = \
			2.05 + 0.3 * sin(_t * 2.3) + 1.5 * surge
		glow.light_energy = 1.6 + 1.3 * surge
	else:
		_disc_mat.emission_energy_multiplier = \
			0.32 + 0.13 * sin(_t * 1.7)
	disc.scale = _disc_base_scale * (1.0 + 0.07 * surge)
	# Motes only while open, and only when a player is near
	# enough to see them (WebGL particle budget discipline,
	# same rule as the brazier proximity gate).
	_gate_acc += delta
	if _gate_acc >= 0.5:
		_gate_acc = 0.0
		var near := false
		var ps: Array = get_tree().get_nodes_in_group("player")
		if ps.size() > 0:
			near = (ps[0] as Node3D).global_position.distance_to(
				global_position) < 30.0
		motes.emitting = active and near

func _set_visuals() -> void:
	if disc and disc.material_override:
		_disc_mat = disc.material_override.duplicate()
		if active:
			_disc_mat.albedo_color = Color(0.62, 0.4, 1.0, 0.9)
			_disc_mat.emission = Color(0.55, 0.3, 1.0)
			_disc_mat.emission_energy_multiplier = 2.2
		else:
			_disc_mat.albedo_color = Color(0.3, 0.24, 0.45, 0.55)
			_disc_mat.emission = Color(0.3, 0.2, 0.6)
			_disc_mat.emission_energy_multiplier = 0.35
		disc.material_override = _disc_mat
	if ring and ring.material_override:
		_ring_mat = ring.material_override.duplicate()
		if active:
			_ring_mat.albedo_color = Color(0.52, 0.54, 0.64)
			_ring_mat.emission_enabled = true
			_ring_mat.emission = Color(0.45, 0.3, 0.9)
			_ring_mat.emission_energy_multiplier = 0.5
		else:
			_ring_mat.albedo_color = Color(0.3, 0.31, 0.38)
			_ring_mat.emission_enabled = false
		ring.material_override = _ring_mat
	if base and base.material_override:
		_base_mat = base.material_override.duplicate()
		_base_mat.emission_energy_multiplier = 0.9 if active else 0.25
		base.material_override = _base_mat
	if glow:
		glow.visible = active

func _on_body_entered(body: Node3D) -> void:
	if active and body.is_in_group("player"):
		portal_entered.emit()
