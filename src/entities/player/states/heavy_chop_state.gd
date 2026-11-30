class_name HeavyChopState
extends RefCounted
## Grounded Heavy Overhead Chop (Triangle / C while on the floor):
## a deliberate, weighty two-handed cleave — long windup, fully
## committed (no cancels), heavy damage that cracks Boneguard
## shields and pierces the Warden's guarded stance. The same
## button in mid-air is the Plunge instead (input routes by floor).

var t: float = 0.0
var hit_done: bool = false

func enter(p) -> void:
	t = 0.0
	hit_done = false
	p.heavy_buffered = false
	p.begin_heavy_step()

func physics_update(p, delta: float) -> String:
	t += delta
	p.apply_horizontal(delta, 0.2)
	if not hit_done and t >= p.cfg.heavy_chop_active_at:
		hit_done = true
		p.perform_heavy_chop()
	if t >= p.cfg.heavy_chop_duration:
		return "locomotion"
	return ""
