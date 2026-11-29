class_name HurtGrimState
extends RefCounted
## Hurt stagger (knockback decay). Grim transformation itself is a timed
## flag on the player (invulnerable + scythe cleaves), not a movement lock.

func physics_update(p, delta: float) -> String:
	p.apply_horizontal(delta, 0.1)
	if p.hurt_left > 0.0:
		return ""
	return "locomotion" if p.is_on_floor() else "aerial"
