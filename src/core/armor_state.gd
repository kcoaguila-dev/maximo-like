class_name ArmorState
extends RefCounted
## Pure armor-tier state machine: GOLD -> SILVER -> BOXERS -> DEAD.
## One hit strips exactly one tier. Pure: no nodes, no signals.

enum Tier { DEAD, BOXERS, SILVER, GOLD }

var tier: int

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

## Armor pickup: raises exactly one tier, capped at GOLD. No-op when dead.
func upgrade() -> int:
	if tier != Tier.DEAD and tier < Tier.GOLD:
		tier += 1
	return tier

## Shrine recovery: BOXERS -> SILVER only. No-op for DEAD/SILVER/GOLD.
## Returns the resulting tier.
func restore_to_silver() -> int:
	if tier == Tier.BOXERS:
		tier = Tier.SILVER
	return tier

## Respawn rule (GDD): always back in Silver, never dead, never Gold.
func respawn() -> int:
	tier = Tier.SILVER
	return tier

func speed_multiplier(cfg: TuningConfig) -> float:
	return cfg.boxers_speed_multiplier if is_boxers() else 1.0

func spirit_multiplier(cfg: TuningConfig) -> float:
	return cfg.boxers_spirit_multiplier if is_boxers() else 1.0
