class_name MeleeComboState
extends RefCounted
## 3-hit combo: active window mid-swing, hitstop on connect, recovery
## cancellable into guard or jump, buffered attack chains the next step.

var t: float = 0.0
var hit_done: bool = false
const DURATION: float = 0.34
const ACTIVE_AT: float = 0.08

func enter(p) -> void:
	t = 0.0
	hit_done = false
	p.attack_buffered = false
	p.begin_swing_step()

func physics_update(p, delta: float) -> String:
	t += delta
	p.apply_horizontal(delta, 0.25)
	if not hit_done and t >= ACTIVE_AT:
		hit_done = true
		p.perform_swing_hit()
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
	if t >= DURATION:
		if p.attack_buffered and p.combo_step < 2:
			p.combo_step += 1
			p.attack_buffered = false
			t = 0.0
			hit_done = false
			p.begin_swing_step()
			return ""
		p.combo_step = 0
		p.combo_idle_time = 0.0
		return "locomotion"
	return ""
