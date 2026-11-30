class_name CombatDirector
extends RefCounted
## Attack-token director (pure): at most
## cfg.max_simultaneous_attackers enemies may hold a windup token
## at once, so a pack pressures the player in turns instead of
## swinging as one blob. Tokenless enemies circle at a flank ring
## (EnemyBase reads holds() to decide). A lone enemy always gets
## a token immediately — solo fights are unchanged.
##
## Holders are tracked by object reference; freed holders are
## pruned lazily on acquire, and EnemyBase also releases on
## death / stagger-cancel / tree exit. The shared instance is a
## plain static — no autoload — and scene teardown empties it via
## those releases.

var _holders: Array = []

static var _shared: CombatDirector = null

static func shared() -> CombatDirector:
	if _shared == null:
		_shared = CombatDirector.new()
	return _shared

static func reset_shared() -> void:
	_shared = null

func _prune() -> void:
	for i in range(_holders.size() - 1, -1, -1):
		if not is_instance_valid(_holders[i]):
			_holders.remove_at(i)

## Take a windup token. Re-acquiring while already holding is a
## no-op success (a chained windup keeps its seat).
func try_acquire(enemy: Object, cfg: TuningConfig) -> bool:
	if enemy == null or not is_instance_valid(enemy):
		return false
	if _holders.has(enemy):
		return true
	_prune()
	if _holders.size() >= cfg.max_simultaneous_attackers:
		return false
	_holders.append(enemy)
	return true

func release(enemy: Object) -> void:
	_holders.erase(enemy)

func holds(enemy: Object) -> bool:
	return enemy != null and _holders.has(enemy)

func attacker_count() -> int:
	_prune()
	return _holders.size()
