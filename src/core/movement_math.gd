class_name MovementMath
extends RefCounted
## Pure movement decisions: coyote, jump buffer, mantle eligibility, accel.

static func within_coyote(time_since_grounded: float, cfg: TuningConfig) -> bool:
	return time_since_grounded >= 0.0 and time_since_grounded <= cfg.coyote_time

static func buffer_active(buffer_age: float, cfg: TuningConfig) -> bool:
	return buffer_age >= 0.0 and buffer_age <= cfg.jump_buffer

## Number of jumps available: grounded/coyote resets to 2 (jump + double jump).
static func can_jump(jumps_used: int, grounded: bool, time_since_grounded: float, buffer_age: float, cfg: TuningConfig) -> bool:
	if not buffer_active(buffer_age, cfg):
		return false
	if grounded or within_coyote(time_since_grounded, cfg):
		return jumps_used < 1
	return jumps_used < 2

static func can_mantle(rise: float, cfg: TuningConfig) -> bool:
	return rise >= cfg.mantle_min_rise and rise <= cfg.mantle_max_rise

## Snappy horizontal approach: move current XZ velocity toward target.
static func approach_horizontal(vel: Vector3, wish_dir: Vector3, speed: float, accel: float, delta: float) -> Vector3:
	var target: Vector3 = wish_dir * speed
	var out: Vector3 = vel
	out.x = move_toward(vel.x, target.x, accel * delta)
	out.z = move_toward(vel.z, target.z, accel * delta)
	return out
