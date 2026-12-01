class_name MovingPlatform
extends AnimatableBody3D
## Moving ground (Maximo set-piece): ping-pongs between its placed
## position and position + offset — dwell at the start, an eased
## one-way travel (smoothstep, so it settles into each end instead
## of snapping), dwell at the far end, eased return. Motion is set
## in _physics_process with sync_to_physics on, so the physics
## server carries a standing rider. The deck is a PS2-timber CSG
## slab (BridgeDeck), matching the stage's fixed bridge decks.
##
## Timings come from config/tuning.tres by profile ("bog" /
## "lift"); profile "custom" uses the exported cycle_time /
## dwell_time as-is (the generator's legacy gauntlet ferries set
## explicit values, the same pattern as the RollingBell's props).
## Fail-closed: a zero offset or no positive cycle time anywhere
## means the platform simply stays where it was placed.
##
## LEGACY COMPAT (attack-cycle pass, 2026-12-01): the stage .tscn
## on disk was generated against this script's previous API and
## its Ferry instances carry only travel_offset / speed. When an
## instance sets ONLY those, fall back to the old motion verbatim
## (sine sweep both sides of the placed position) so the shipped
## stage's ferries move as authored. The current generator emits
## the new props, so a stage regen retires this path.

static var _tuning_cache: TuningConfig = null

static func tuning_cfg() -> TuningConfig:
	if _tuning_cache == null:
		_tuning_cache = load("res://config/tuning.tres")
	return _tuning_cache

## Far endpoint, relative to the placed position.
@export var offset: Vector3 = Vector3.ZERO
## Which tuning.tres timing pair to read when a timing export
## below is left at 0. "custom" never reads tuning.
@export_enum("bog", "lift", "custom") var profile: String = "custom"
## One-way travel time in seconds. 0 = take the profile's value.
@export var cycle_time: float = 0.0
## Pause at each end in seconds. 0 = take the profile's value.
@export var dwell_time: float = 0.0
## Where inside the full ping-pong cycle the platform starts,
## as a 0..1 fraction (0 = dwelling at the placed position).
@export var phase: float = 0.0
## Legacy props (see header): only read when the new API above
## is entirely unset on the instance.
@export var travel_offset: Vector3 = Vector3.ZERO
@export var speed: float = 0.0

var start_pos: Vector3
var _cycle: float = 0.0  # resolved one-way travel time
var _dwell: float = 0.0  # resolved dwell time
var _clock: float = 0.0
var _legacy: bool = false
var _legacy_t: float = 0.0

func _ready() -> void:
	sync_to_physics = true
	start_pos = global_position
	_legacy = offset == Vector3.ZERO and cycle_time <= 0.0 \
		and profile == "custom" and travel_offset != Vector3.ZERO \
		and speed > 0.0
	_cycle = cycle_time
	_dwell = dwell_time
	var cfg: TuningConfig = tuning_cfg()
	if profile == "bog":
		if _cycle <= 0.0:
			_cycle = cfg.moving_platform_bog_cycle
		if _dwell <= 0.0:
			_dwell = cfg.moving_platform_bog_dwell
	elif profile == "lift":
		if _cycle <= 0.0:
			_cycle = cfg.moving_platform_lift_cycle
		if _dwell <= 0.0:
			_dwell = cfg.moving_platform_lift_dwell
	if _cycle <= 0.0:
		_cycle = 0.0  # fail-closed: no valid timing, no motion
	_dwell = maxf(_dwell, 0.0)
	_clock = clampf(phase, 0.0, 1.0) * _period()
	global_position = start_pos + offset * _travel_at(_clock)

func _period() -> float:
	return 2.0 * (_cycle + _dwell)

## Travel fraction 0..1 (0 = at start, 1 = at far end) for a
## point on the ping-pong clock.
func _travel_at(clock: float) -> float:
	if _cycle <= 0.0:
		return 0.0
	var lt: float = fmod(clock, _period())
	if lt < _dwell:
		return 0.0
	if lt < _dwell + _cycle:
		return smoothstep(0.0, 1.0, (lt - _dwell) / _cycle)
	if lt < 2.0 * _dwell + _cycle:
		return 1.0
	return 1.0 - smoothstep(0.0, 1.0,
			(lt - 2.0 * _dwell - _cycle) / _cycle)

func _physics_process(delta: float) -> void:
	if _legacy:
		_legacy_t += delta
		global_position = start_pos \
			+ travel_offset * sin(_legacy_t * speed)
		return
	if _cycle <= 0.0 or offset == Vector3.ZERO:
		return
	_clock += delta
	global_position = start_pos + offset * _travel_at(_clock)
