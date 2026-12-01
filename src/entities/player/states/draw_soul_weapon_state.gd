class_name DrawSoulWeaponState
extends RefCounted
## Committed Soul Weapon draw (Part 1): the knight pulls the
## back-carried blade free over cfg.soul_draw_duration seconds.
## Fully VULNERABLE — this state grants zero i-frames, and any
## hit that lands routes through take_damage into the hurt
## state, cancelling the draw (the damage still applies). Only
## a completed draw raises the soul stance.

var t: float = 0.0

func enter(p) -> void:
	t = 0.0
	p.soul_draw_started.emit()

func physics_update(p, delta: float) -> String:
	t += delta
	p.apply_horizontal(delta, 0.3)
	if t >= p.cfg.soul_draw_duration:
		p.soul_weapon_active = true
		p.soul_weapon_drawn.emit()
		return "locomotion"
	return ""
