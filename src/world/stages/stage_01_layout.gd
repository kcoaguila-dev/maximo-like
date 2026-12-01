class_name Stage01Layout
extends RefCounted
## Pure layout data for Stage 1 v2 (7-zone organic S-curve, KayKit build):
## the validator checks below describe the built stage's actual discrete
## gaps/steps on the critical path (see stage_01_graveyard.tscn, generated
## by tools/gen_stage01_v2.py). Sloped terrain (terraces, ramps, the bog
## carve) is walkable and needs no entry; double-jump exploration routes
## (meadow boulders, springboard -> overlook) are asserted against
## JumpMetrics.double_jump_height in the stage test instead, because
## StageValidator models the single jump. If the scene changes, this data
## must change with it — the stage test asserts both the validator pass
## and the zone roster. Jump reach/height come from tuning via
## StageValidator.

static func validator_checks() -> Array:
	return [
		{"kind": "gap", "size": 1.6, "name": "zone3 bog stepping-stone hop"},
		{"kind": "step", "size": 0.95, "name": "zone3 alcove branch stone rise"},
		{"kind": "step", "size": 0.75, "name": "zone4 undercroft exit step"},
		{"kind": "step", "size": 0.8, "name": "zone5 trap pit escape step"},
		{"kind": "step", "size": 0.3, "name": "zone5 catacomb threshold"},
		{"kind": "step", "size": 0.75, "name": "zone6 bridge deck S1 to S2 rise"},
		{"kind": "step", "size": 0.6, "name": "zone6 S2 to ferry platform rise"},
		{"kind": "gap", "size": 1.6, "name": "zone6 ferry to S3 deck hop"},
		{"kind": "step", "size": 0.4, "name": "zone6 S3 to summit landing rise"},
	]

static func zone_enemy_counts() -> Array:
	# Z1 courtyard: 2 skeletons. Z2 meadow: 3 skeletons + 1 spitter +
	# 3 ambush graves. Z3 bog: 1 spitter. Z4 terraces:
	# 2 boneguards + 1 skeleton + 1 spitter + 1 undercroft ambush +
	# the Crypt Captain (Part 2). Z5 catacombs: 4 lockdown-wave
	# enemies + 2 skeletons + 1 boneguard + 1 trap-room ambush.
	# Z6 bridge: 2 skeletons + 1 spitter.
	# Z7 summit: the Warden. Total 28.
	# (Crows removed 2026-12-01: WebGL render-load fix.)
	return [2, 7, 1, 6, 8, 3, 1]
