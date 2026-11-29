class_name StageScore
extends RefCounted
## Pure mastery-rank calculator for the stage-clear scorecard.
## Zero SceneTree deps: fractions in, letter out. Thresholds are the
## Stage 1 mastery contract (spec-locked):
##   S: every secret, >= 90% kills, no deaths.
##   A: >= 75% secrets, >= 75% kills, at most one death.
##   B: >= 50% kills.  C: cleared any other way.

static func compute_rank(kills: int, total_enemies: int, secrets: int, total_secrets: int, deaths: int) -> String:
	var kf: float = float(kills) / maxf(float(total_enemies), 1.0)
	var sf: float = float(secrets) / maxf(float(total_secrets), 1.0)
	if sf >= 1.0 and kf >= 0.9 and deaths == 0:
		return "S"
	if sf >= 0.75 and kf >= 0.75 and deaths <= 1:
		return "A"
	if kf >= 0.5:
		return "B"
	return "C"
