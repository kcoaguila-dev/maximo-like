class_name HeavyChopState
extends RefCounted
## Grounded Heavy Overhead Chop (Triangle / C while on the floor):
## a deliberate, weighty two-handed cleave — long windup, heavy
## damage that cracks Boneguard shields and pierces the Warden's
## guarded stance. Committed through the swing, but guard/dodge
## defensive cancels open just after the active window opens
## (active_at + 0.08). The same button in mid-air is the Plunge
## instead (input routes by floor).
##
## Phase B: the hit is a swept window [active_at, active_end]
## queried every physics frame with a per-swing hit set, like
## the melee combo — a target stepping in late still gets cleaved.

var t: float = 0.0
var _hit_ids: Array = []
var _announced: bool = false

func enter(p) -> void:
	t = 0.0
	_hit_ids.clear()
	_announced = false
	p.heavy_buffered = false
	p.begin_heavy_step()

func physics_update(p, delta: float) -> String:
	t += delta
	p.apply_horizontal(delta, 0.2)
	if t >= p.cfg.heavy_chop_active_at and t <= p.cfg.heavy_chop_active_end:
		p.perform_heavy_chop_swept(_hit_ids, not _announced)
		_announced = true
	if t >= p.cfg.heavy_chop_active_at + 0.08:
		if p.dodge_buffered and p.dodge_cooldown_left <= 0.0:
			p.dodge_buffered = false
			return "dodge"
		if p.guard_held:
			return "guard"
	# Heavy -> Light mix (2026-12-01, Kazuo's Maximo note): once
	# the chop has landed its window, a buffered light press flows
	# straight into combo step 1 (the quick return slash) instead
	# of eating the chop's long recovery — Triangle/Square mixing
	# now runs both ways (the combo state branches Light -> Heavy).
	if t >= p.cfg.heavy_chop_active_end and p.attack_buffered:
		p.attack_buffered = false
		p.combo_step = 1
		return "melee"
	if t >= p.cfg.heavy_chop_duration:
		return "locomotion"
	return ""
