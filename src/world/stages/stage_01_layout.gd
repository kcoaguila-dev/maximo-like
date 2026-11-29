class_name Stage01Layout
extends RefCounted
## Pure layout data for Stage 1 (5-zone S-curve): the validator checks
## below describe the built stage's actual gaps/steps (see
## stage_01_graveyard.tscn). If the scene changes, this data must change
## with it — the stage test asserts both the validator pass and the
## zone roster. Jump reach/height come from tuning via StageValidator.

static func validator_checks() -> Array:
	return [
		{"kind": "step", "size": 0.9, "name": "zone1 side ledge step"},
		{"kind": "gap", "size": 2.7, "name": "zone2 entry gap (courtyard to stone A)"},
		{"kind": "step", "size": 0.3, "name": "zone2 stone A rise"},
		{"kind": "gap", "size": 1.7, "name": "zone2 gap A to crumbling ledge"},
		{"kind": "gap", "size": 1.7, "name": "zone2 gap ledge to stone B"},
		{"kind": "gap", "size": 1.7, "name": "zone2 gap stone B to crumbling ledge 2"},
		{"kind": "gap", "size": 2.5, "name": "zone2 exit gap to terrace 1"},
		{"kind": "gap", "size": 2.7, "name": "zone2 side island gap"},
		{"kind": "step", "size": 0.75, "name": "zone3 terrace step A"},
		{"kind": "step", "size": 0.75, "name": "zone3 terrace step B"},
		{"kind": "step", "size": 0.75, "name": "zone3 terrace step C"},
		{"kind": "step", "size": 0.75, "name": "zone3 terrace step D"},
		{"kind": "gap", "size": 1.9, "name": "zone4 moving platform worst-case west gap"},
		{"kind": "gap", "size": 1.9, "name": "zone4 moving platform worst-case east gap"},
		{"kind": "step", "size": 0.5, "name": "zone5 summit stair 1"},
		{"kind": "step", "size": 0.5, "name": "zone5 summit stair 2"},
		{"kind": "step", "size": 0.5, "name": "zone5 summit stair 3"},
		{"kind": "step", "size": 0.9, "name": "zone3 high road pillar rise"},
		{"kind": "step", "size": 0.6, "name": "zone3 pillar to catwalk step"},
		{"kind": "step", "size": 0.74, "name": "undercroft return stair rise"},
		{"kind": "gap", "size": 1.1, "name": "meadow entry stone gap"},
		{"kind": "gap", "size": 3.0, "name": "meadow exit gap to zone2 stone A"},
		{"kind": "step", "size": 0.8, "name": "meadow terrace B rise"},
		{"kind": "step", "size": 0.75, "name": "catacomb landing drop step"},
		{"kind": "step", "size": 0.45, "name": "catacomb return rise"},
		{"kind": "gap", "size": 1.0, "name": "catacomb return step gap"},
		{"kind": "step", "size": 0.75, "name": "trap room return stair rise"},
	]

static func zone_enemy_counts() -> Array:
	# Z1: 2 skeletons; Z1B meadow: 2 skeletons + spitter + 3 ambush;
	# Z2: 1 spitter; Z3: 2 boneguards + 2 skeletons; Z3B catacombs:
	# 2 skeletons + boneguard + 1 ambush; Z4: boneguard + 2 skeletons
	# + spitter; Z5: the Warden. (Ambush skeletons included.)
	return [2, 9, 2, 5, 8, 5, 3]
