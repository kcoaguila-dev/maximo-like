class_name PlungeState
extends RefCounted
## Downward sword plunge: fast fall, bounce off enemies (Grim +bounce),
## shatter breakables below, short recovery on plain ground.

var landed_timer: float = -1.0

func enter(p) -> void:
	landed_timer = -1.0
	p.attack_buffered = false
	p.velocity.x *= 0.2
	p.velocity.z *= 0.2

func physics_update(p, delta: float) -> String:
	if landed_timer >= 0.0:
		landed_timer += delta
		p.apply_horizontal(delta, 0.2)
		if landed_timer > 0.15:
			return "locomotion"
		return ""
	p.velocity.y = -p.cfg.plunge_fall_speed
	if p.plunge_strike():
		return "aerial"
	if p.is_on_floor():
		landed_timer = 0.0
		p.gold_shockwave(null)  # Gold Armor: landing burst (no-op below Gold)
		p.quake_shockwave(null)  # Quake Plunge relic: any-tier landing burst
	return ""
