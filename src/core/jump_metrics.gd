class_name JumpMetrics
extends RefCounted
## Analytical jump reach from tuning values. Static only, fail-closed:
## non-positive gravity/velocity/speed yields 0, never a bogus reach.

static func max_jump_height(jump_velocity: float, gravity: float) -> float:
	if jump_velocity <= 0.0 or gravity <= 0.0:
		return 0.0
	return (jump_velocity * jump_velocity) / (2.0 * gravity)

static func flat_air_time(jump_velocity: float, gravity: float) -> float:
	if jump_velocity <= 0.0 or gravity <= 0.0:
		return 0.0
	return 2.0 * jump_velocity / gravity

static func max_gap_distance(speed: float, jump_velocity: float, gravity: float) -> float:
	if speed <= 0.0:
		return 0.0
	return speed * flat_air_time(jump_velocity, gravity)

## Second jump fired at the first apex: first height + scaled second height.
static func double_jump_height(jump_velocity: float, scale: float, gravity: float) -> float:
	if scale <= 0.0:
		return 0.0
	var second: float = jump_velocity * scale
	return max_jump_height(jump_velocity, gravity) + max_jump_height(second, gravity)
