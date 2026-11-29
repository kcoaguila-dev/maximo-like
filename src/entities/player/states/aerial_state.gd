class_name AerialState
extends RefCounted
## Airborne: gravity, air control, double jump, plunge entry, mantle, landing.

func physics_update(p, delta: float) -> String:
	p.apply_horizontal(delta, p.cfg.air_control)
	if p.plunge_requested:
		p.plunge_requested = false
		return "plunge"
	if p.consume_jump_if_possible():
		return ""
	if p.try_mantle():
		return "locomotion"
	if p.is_on_floor():
		p.land()
		return "locomotion"
	return ""
