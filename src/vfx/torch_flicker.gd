extends OmniLight3D
## Catacomb torch: warm amber light with a deterministic flame flicker
## (two detuned sines; phase from the instance id so torches never sync).

var _base: float = 1.1
var _phase: float = 0.0

func _ready() -> void:
	_base = light_energy
	_phase = float(get_instance_id() % 13) * 1.7

func _process(delta: float) -> void:
	_phase += delta * 11.0
	light_energy = _base * (1.0 + 0.10 * sin(_phase) + 0.05 * sin(_phase * 2.7 + 1.3))
