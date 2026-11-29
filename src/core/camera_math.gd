class_name CameraMath
extends RefCounted
## Pure camera math: pitch clamp and soft lock-on yaw steering.

static func clamp_pitch(pitch: float, cfg: TuningConfig) -> float:
	return clampf(pitch, cfg.camera_pitch_min, cfg.camera_pitch_max)

## Yaw that looks from `from` toward `to` (Godot forward is -Z).
static func yaw_toward_point(from: Vector3, to: Vector3) -> float:
	var d: Vector3 = to - from
	if d.length() < 0.001:
		return 0.0
	return atan2(-d.x, -d.z)

## Step current yaw toward desired by at most max_step radians (shortest arc).
static func step_yaw(current: float, desired: float, max_step: float) -> float:
	var diff: float = wrapf(desired - current, -PI, PI)
	var step: float = clampf(diff, -absf(max_step), absf(max_step))
	return current + step
