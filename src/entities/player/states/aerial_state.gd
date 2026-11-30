class_name AerialState
extends RefCounted
## Airborne: gravity, air control, double jump, plunge entry, mantle, landing.

func physics_update(p, delta: float) -> String:
	p.apply_horizontal(delta, p.cfg.air_control)
	if p.plunge_requested:
		p.plunge_requested = false
		return "plunge"
	# Mid-air slash: Attack while RISING slashes once per jump (Attack
	# while falling sets plunge_requested in PlayerInput instead).
	if p.attack_buffered and not p.air_slash_used and p.velocity.y > 0.0:
		p.attack_buffered = false
		p.air_slash_used = true
		p.velocity.y = maxf(p.velocity.y, 1.5)
		p.perform_air_slash()
		return ""
	if p.consume_jump_if_possible():
		return ""
	if p.try_mantle():
		# try_mantle already moved the FSM into the mantle state;
		# returning a state name here would stomp it.
		return ""
	if p.is_on_floor():
		p.land()
		return "locomotion"
	return ""
