class_name MantleState
extends RefCounted
## Mantle (Phase B rework): instead of the old teleport, the
## knight arcs up and over the ledge over cfg.mantle_duration
## seconds — position is interpolated from the captured start to
## the ledge top with a small hop curve, velocity zeroed — then
## lands in locomotion with a dust puff (mantle_landed signal;
## VFX/anim subscribe, gameplay never listens).

var t: float = 0.0

func enter(p) -> void:
	t = 0.0

func physics_update(p, delta: float) -> String:
	t += delta
	var k: float = clampf(t / p.cfg.mantle_duration, 0.0, 1.0)
	var pos: Vector3 = p.mantle_from.lerp(p.mantle_to, k)
	pos.y += sin(k * PI) * p.cfg.mantle_arc_height
	p.global_position = pos
	p.velocity = Vector3.ZERO
	if k >= 1.0:
		p.jumps_used = 0
		p.mantle_landed.emit(p.global_position)
		return "locomotion"
	return ""
