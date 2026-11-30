class_name RelicState
extends RefCounted
## Pure relic ownership for the mid-stage power-up chests
## (flameblade / storm_boomerang / quake_plunge). No Node
## dependencies: the player owns one instance, chests grant through
## it, and combat/VFX/HUD read it or listen for the signal.

signal relic_acquired(relic_id: String)

const FLAMEBLADE := "flameblade"
const STORM_BOOMERANG := "storm_boomerang"
const QUAKE_PLUNGE := "quake_plunge"

var _owned: Dictionary = {}

## Grants a relic. Returns true only the first time — a re-opened
## or duplicated grant never re-fires the acquisition signal.
func acquire(relic_id: String) -> bool:
	if relic_id == "" or _owned.has(relic_id):
		return false
	_owned[relic_id] = true
	relic_acquired.emit(relic_id)
	return true

func has(relic_id: String) -> bool:
	return _owned.has(relic_id)

func ids() -> Array:
	return _owned.keys()

func count() -> int:
	return _owned.size()
