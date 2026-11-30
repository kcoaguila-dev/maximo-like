class_name ImpactFlasher
extends Node3D
## Pooled impact lights (Phase D): exactly two OmniLight3D,
## reused round-robin for 0.08 s presentation pulses — parry
## gold, Flameblade amber, storm cyan. WebGL2 budget: never
## more than these two dynamic lights, and both are dark
## (visible = false) outside a pulse. Pure presentation: it is
## told where and what color by CombatVfx's signal handlers and
## touches no gameplay state.

var _lights: Array = []
var _left: Array = [0.0, 0.0]
var _next: int = 0

func setup(cfg: TuningConfig) -> void:
	for i in 2:
		var l := OmniLight3D.new()
		l.light_energy = cfg.impact_flash_energy
		l.omni_range = cfg.impact_flash_range
		l.omni_attenuation = 1.2
		l.shadow_enabled = false
		l.visible = false
		add_child(l)
		_lights.append(l)

## Fire the next pooled light at pos in color for duration s.
func flash(pos: Vector3, color: Color, duration: float) -> void:
	if _lights.is_empty():
		return
	var l: OmniLight3D = _lights[_next]
	_left[_next] = duration
	_next = (_next + 1) % _lights.size()
	l.light_color = color
	l.global_position = pos
	l.visible = true

func active_count() -> int:
	var n: int = 0
	for l in _lights:
		if (l as OmniLight3D).visible:
			n += 1
	return n

func _process(delta: float) -> void:
	for i in _lights.size():
		if _left[i] > 0.0:
			_left[i] -= delta
			if _left[i] <= 0.0:
				(_lights[i] as OmniLight3D).visible = false
