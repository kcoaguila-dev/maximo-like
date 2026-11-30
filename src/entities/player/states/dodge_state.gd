class_name DodgeState
extends RefCounted
## Dodge-roll: a fast burst along the wish direction (facing if neutral)
## with i-frames and a forward body tilt. Buffering Attack in the second
## half exits into a 360-degree Spin-Slash. Entered from locomotion, or
## by cancelling melee recovery (t >= 0.18), cooldown-gated.

var t: float = 0.0
var dir: Vector3 = Vector3.ZERO

func enter(p) -> void:
	t = 0.0
	p.dodge_buffered = false
	p.dodge_cooldown_left = p.cfg.dodge_cooldown
	p.invuln_left = maxf(p.invuln_left, p.cfg.dodge_iframes)
	var wish: Vector3 = p.rig.wish_direction(p.move_input) if p.rig else Vector3.ZERO
	wish.y = 0.0
	if wish.length() < 0.1:
		wish = PlayerCombat.facing_dir(p)
	dir = wish.normalized()

func physics_update(p, delta: float) -> String:
	t += delta
	p.velocity.x = dir.x * p.cfg.dodge_speed
	p.velocity.z = dir.z * p.cfg.dodge_speed
	# Roll tilt: pitch INTO the roll direction, level by the end.
	# rotation.x positive tips the rig backward (the old +0.85 was
	# a 49-degree back-lean, not a roll); the sign follows the
	# roll-vs-facing dot so back-rolls tip back and side-rolls
	# stay near level.
	var prog: float = clampf(t / p.cfg.dodge_duration, 0.0, 1.0)
	var into: float = dir.dot(PlayerCombat.facing_dir(p))
	p.body_pivot.rotation.x = -0.6 * sin(prog * PI) * into
	if t >= p.cfg.dodge_duration * 0.5 and p.attack_buffered:
		p.attack_buffered = false
		p.perform_spin_slash()
		return "locomotion"
	if t >= p.cfg.dodge_duration:
		return "locomotion" if p.is_on_floor() else "aerial"
	return ""

func exit(p) -> void:
	p.body_pivot.rotation.x = 0.0
