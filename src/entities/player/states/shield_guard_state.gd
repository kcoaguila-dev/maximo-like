class_name ShieldGuardState
extends RefCounted
## Frontal guard: slow movement; blocking itself is resolved in
## PlayerController.take_damage via CombatMath while this state is active.

func physics_update(p, delta: float) -> String:
	if p.shield_broken:
		return "locomotion"
	if not p.guard_held:
		return "locomotion"
	if not p.is_on_floor():
		return "aerial"
	if p.consume_jump_if_possible():
		return "aerial"
	p.apply_horizontal(delta, 0.35)
	return ""
