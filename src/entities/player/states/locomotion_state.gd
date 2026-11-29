class_name LocomotionState
extends RefCounted
## Grounded movement. Jump, attack, guard, and falling are delegated.

func physics_update(p, delta: float) -> String:
	p.apply_horizontal(delta, 1.0)
	if not p.is_on_floor():
		return "aerial"
	if p.consume_jump_if_possible():
		return "aerial"
	if p.attack_buffered:
		return "melee"
	if p.guard_held:
		return "guard"
	return ""
