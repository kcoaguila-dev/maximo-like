class_name StageValidator
extends RefCounted
## Verifies platform gaps/heights against JumpMetrics at the tuning safety
## factor. Fail-closed: non-positive inputs are failures, never passes.

const JumpMetricsScript := preload("res://src/core/jump_metrics.gd")

static func validate_gap(gap_m: float, cfg: TuningConfig) -> Dictionary:
	var reach: float = JumpMetricsScript.max_gap_distance(cfg.move_speed, cfg.jump_velocity, cfg.gravity)
	var allowed: float = reach * cfg.validator_safety_factor
	if gap_m <= 0.0 or reach <= 0.0:
		return {"ok": false, "reach_m": reach, "allowed_m": allowed, "reason": "non-positive gap or reach"}
	return {"ok": gap_m <= allowed, "reach_m": reach, "allowed_m": allowed, "reason": ""}

static func validate_step(height_m: float, cfg: TuningConfig) -> Dictionary:
	var max_h: float = JumpMetricsScript.max_jump_height(cfg.jump_velocity, cfg.gravity)
	var allowed: float = max_h * cfg.validator_safety_factor
	if height_m <= 0.0 or max_h <= 0.0:
		return {"ok": false, "max_height_m": max_h, "allowed_m": allowed, "reason": "non-positive height or jump"}
	return {"ok": height_m <= allowed, "max_height_m": max_h, "allowed_m": allowed, "reason": ""}

## checks: Array of {"kind": "gap"|"step", "size": float, "name": String}.
## Returns an Array of failure dictionaries; empty array means the level passes.
static func validate_level(checks: Array, cfg: TuningConfig) -> Array:
	var failures: Array = []
	for c in checks:
		var kind: String = str(c.get("kind", ""))
		var size: float = float(c.get("size", 0.0))
		var result: Dictionary
		match kind:
			"gap": result = validate_gap(size, cfg)
			"step": result = validate_step(size, cfg)
			_:
				failures.append({"name": str(c.get("name", "?")), "reason": "unknown check kind"})
				continue
		if not bool(result["ok"]):
			failures.append({"name": str(c.get("name", "?")), "kind": kind, "size": size, "allowed_m": result["allowed_m"], "reason": str(result["reason"])})
	return failures
