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
const GLASS_EMBER := "glass_ember"

## Synergies (Phase C): pairs of relics whose combination
## unlocks a third effect. TEMPEST_COUNTER's second half is a
## technique, not a relic — a perfect parry — so ownership of
## the Storm Boomerang alone arms it; the parry triggers it.
const CINDER_QUAKE := "cinder_quake"
const CINDER_DISC := "cinder_disc"
const TEMPEST_COUNTER := "tempest_counter"
const SYNERGIES: Array = [CINDER_QUAKE, CINDER_DISC, TEMPEST_COUNTER]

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

## Pure synergy derivation from owned relics — no state of its
## own, so a synergy can never be owned without its pair.
func has_synergy(synergy_id: String) -> bool:
	match synergy_id:
		CINDER_QUAKE:
			return has(FLAMEBLADE) and has(QUAKE_PLUNGE)
		CINDER_DISC:
			return has(FLAMEBLADE) and has(STORM_BOOMERANG)
		TEMPEST_COUNTER:
			return has(STORM_BOOMERANG)
	return false

func ids() -> Array:
	return _owned.keys()

func count() -> int:
	return _owned.size()
