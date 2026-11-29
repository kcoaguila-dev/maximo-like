class_name Stage01Layout
extends RefCounted
## Pure layout data for Stage 1: the validator checks below describe the
## built stage's actual gaps/steps (see stage_01_graveyard.tscn). If the
## scene changes, this data must change with it — the stage test asserts
## both the validator pass and that key nodes exist at these positions.

static func validator_checks() -> Array:
	return [
		{"kind": "gap", "size": 1.0, "name": "gauntlet1 entry gap"},
		{"kind": "gap", "size": 1.5, "name": "gauntlet1 gap A"},
		{"kind": "gap", "size": 1.5, "name": "gauntlet1 gap B"},
		{"kind": "gap", "size": 2.0, "name": "gauntlet1 exit gap"},
		{"kind": "gap", "size": 1.5, "name": "gauntlet2 entry gap"},
		{"kind": "gap", "size": 2.5, "name": "gauntlet2 gap A"},
		{"kind": "gap", "size": 2.0, "name": "gauntlet2 exit gap"},
		{"kind": "step", "size": 0.0 + 0.4, "name": "ledge top step"},
	]

static func arena_enemy_counts() -> Array:
	return [2, 2, 3]  # arena 1: 2 skeletons; arena 2: boneguard+spitter; arena 3: skeleton+boneguard+spitter
