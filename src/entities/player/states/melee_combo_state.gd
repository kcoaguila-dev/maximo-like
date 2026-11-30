class_name MeleeComboState
extends RefCounted
## 3-hit combo (Phase B cadence): per-step duration and swept
## active window come from TuningConfig. The hit query runs on
## EVERY physics frame inside [active_start, active_end] with a
## per-swing hit set, so a target stepping into the arc mid-swing
## is caught, and no target is ever hit twice by one swing.
## Recovery is cancellable into guard or jump; a buffered attack
## chains the next step, and a heavy pressed inside the cancel
## window (t >= active_end, steps 0/1) branches into Heavy Chop
## on combo end.

var t: float = 0.0
var _hit_ids: Array = []
var _announced: bool = false
var _heavy_branched: bool = false

func _step(p) -> int:
	return clampi(p.combo_step, 0, p.cfg.combo_durations.size() - 1)

func enter(p) -> void:
	t = 0.0
	_hit_ids.clear()
	_announced = false
	_heavy_branched = false
	p.attack_buffered = false
	p.begin_swing_step()

func physics_update(p, delta: float) -> String:
	t += delta
	p.apply_horizontal(delta, 0.25)
	var step: int = _step(p)
	var a_start: float = p.cfg.combo_active_starts[step]
	var a_end: float = p.cfg.combo_active_ends[step]
	if t >= a_start and t <= a_end:
		p.perform_swing_hit_swept(_hit_ids, not _announced)
		_announced = true
	# Light -> Heavy branch: a heavy press that lands inside the
	# cancel window (at/after active_end) chains into the chop
	# when this step ends. The age check keeps an early press —
	# buffered before the window opened — from counting.
	if p.combo_step < 2 and p.heavy_buffered and t >= a_end \
			and p.heavy_buffer_age <= t - a_end + 0.02:
		_heavy_branched = true
	# Defensive cancels open the moment the hit has connected
	# (t >= 0.12): a last-second parry or dodge-roll always
	# answers instantly instead of eating the recovery. Jump
	# cancels from the same beat — its 0.14 s buffer would
	# otherwise expire before a later check ever saw it.
	if t >= 0.12:
		if p.dodge_buffered and p.dodge_cooldown_left <= 0.0:
			p.dodge_buffered = false
			return "dodge"
		if p.guard_held:
			return "guard"
		if p.jump_buffer_age >= 0.0:
			return "aerial" if p.consume_jump_if_possible() else ""
	if t < 0.20:
		return ""
	if p.jump_buffer_age >= 0.0:
		return "aerial" if p.consume_jump_if_possible() else ""
	if t >= p.cfg.combo_durations[step]:
		if _heavy_branched:
			p.heavy_buffered = false
			return "heavy_chop"
		if p.attack_buffered and p.combo_step < 2:
			p.combo_step += 1
			p.attack_buffered = false
			t = 0.0
			_hit_ids.clear()
			_announced = false
			_heavy_branched = false
			p.begin_swing_step()
			return ""
		p.combo_step = 0
		p.combo_idle_time = 0.0
		return "locomotion"
	return ""
