class_name SoulSwingState
extends RefCounted
## Soul Weapon swing (Part 1): a committed two-handed cleave on
## the Heavy Chop's timing (swept window, per-swing hit set,
## same defensive-cancel beat). Entering spends exactly ONE
## soul charge — a swing costs its charge whether it connects
## or whiffs. When the pool runs dry the stance auto-sheaths
## as the last swing ends; a buffered attack chains the next
## swing while charges remain.

var t: float = 0.0
var _hit_ids: Array = []
var _announced: bool = false

func enter(p) -> void:
	t = 0.0
	_hit_ids.clear()
	_announced = false
	p.attack_buffered = false
	p.heavy_buffered = false
	p.begin_heavy_step()
	p.spirits = maxi(p.spirits - p.cfg.spirits_per_soul_charge, 0)
	p.spirits_changed.emit(p.spirits)

func physics_update(p, delta: float) -> String:
	# Toggle pressed mid-swing: sheath early, swing abandoned.
	if not p.soul_weapon_active:
		return "locomotion"
	t += delta
	p.apply_horizontal(delta, 0.2)
	if t >= p.cfg.heavy_chop_active_at and t <= p.cfg.heavy_chop_active_end:
		p.perform_soul_swing_swept(_hit_ids, not _announced)
		_announced = true
	if t >= p.cfg.heavy_chop_active_at + 0.08:
		if p.dodge_buffered and p.dodge_cooldown_left <= 0.0:
			p.dodge_buffered = false
			return "dodge"
		if p.guard_held:
			return "guard"
	if t >= p.cfg.heavy_chop_duration:
		if p.soul_charges() <= 0:
			p.sheath_soul_weapon()
			return "locomotion"
		if p.attack_buffered or p.heavy_buffered:
			enter(p)  # chained swing: spends the next charge
			return ""
		return "locomotion"
	return ""
