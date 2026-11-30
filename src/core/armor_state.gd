class_name ArmorState
extends RefCounted
## Pure armor-tier state machine: GOLD -> SILVER -> BOXERS -> DEAD.
## One hit strips exactly one tier. Pure: no nodes, no signals.

enum Tier { DEAD, BOXERS, SILVER, GOLD }

var tier: int
## Highest tier any raise may reach. GOLD by default; the Glass
## Ember curse (Phase C) clamps it to BOXERS for the stage.
var tier_cap: int = Tier.GOLD

func _init(start_tier: int = Tier.SILVER) -> void:
	tier = clampi(start_tier, Tier.DEAD, Tier.GOLD)

func hp(cfg: TuningConfig) -> int:
	match tier:
		Tier.GOLD: return cfg.gold_hp
		Tier.SILVER: return cfg.silver_hp
		Tier.BOXERS: return cfg.boxers_hp
		_: return 0

func is_dead() -> bool:
	return tier == Tier.DEAD

func is_boxers() -> bool:
	return tier == Tier.BOXERS

## Returns the new tier after taking one hit.
func take_damage() -> int:
	if tier > Tier.DEAD:
		tier -= 1
	return tier

## Armor pickup: raises exactly one tier, capped at GOLD (or at
## the curse cap). No-op when dead.
func upgrade() -> int:
	if tier != Tier.DEAD and tier < mini(Tier.GOLD, tier_cap):
		tier += 1
	return tier

## Shrine recovery: BOXERS -> SILVER only. No-op for DEAD/SILVER/GOLD
## and while a curse caps the tier below SILVER.
## Returns the resulting tier.
func restore_to_silver() -> int:
	if tier == Tier.BOXERS and tier_cap >= Tier.SILVER:
		tier = Tier.SILVER
	return tier

## Respawn rule (GDD): always back in Silver, never dead, never
## Gold — or back in BOXERS while the Glass Ember curse caps it.
func respawn() -> int:
	tier = Tier.SILVER if tier_cap >= Tier.SILVER else Tier.BOXERS
	return tier

func speed_multiplier(cfg: TuningConfig) -> float:
	return cfg.boxers_speed_multiplier if is_boxers() else 1.0

func spirit_multiplier(cfg: TuningConfig) -> float:
	return cfg.boxers_spirit_multiplier if is_boxers() else 1.0
