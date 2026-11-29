class_name CombatMath
extends RefCounted
## Pure combat math: shield durability, throw charges, pogo chains, combo damage. Static only.

## A frontal block absorbs the hit; durability drops by the incoming damage.
## Returns {durability, broken, absorbed}. Fail-closed on negative inputs.
static func shield_after_block(durability: float, incoming: float, _cfg: TuningConfig) -> Dictionary:
	var d: float = maxf(durability, 0.0)
	var dmg: float = maxf(incoming, 0.0)
	var absorbed: float = minf(d, dmg)
	var after: float = d - dmg
	return {"durability": maxf(after, 0.0), "broken": after <= 0.0 and dmg > 0.0, "absorbed": absorbed}

## Shield regen: nothing before the delay, then regen_per_second, capped at max.
static func shield_after_regen(durability: float, seconds_since_hit: float, delta: float, cfg: TuningConfig) -> float:
	if durability <= 0.0 or durability >= cfg.shield_max_durability:
		return clampf(durability, 0.0, cfg.shield_max_durability)
	if seconds_since_hit < cfg.shield_regen_delay:
		return durability
	return minf(durability + cfg.shield_regen_per_second * delta, cfg.shield_max_durability)

## Shield Boomerang charges (Death's Door pivot): melee earns throws.
## event is "kill" or "bounce"; anything else grants nothing (fail-closed).
static func throw_charge_after_event(charges: float, event: String, cfg: TuningConfig) -> float:
	var gain: float = 0.0
	match event:
		"kill": gain = cfg.throw_charge_per_kill
		"bounce": gain = cfg.throw_charge_per_bounce
		_: gain = 0.0
	return clampf(charges + gain, 0.0, float(cfg.throw_max_charges))

## A throw needs a full charge and a working shield to throw.
static func can_throw_shield(charges: float, shield_broken: bool) -> bool:
	return charges >= 1.0 and not shield_broken

## Pogo chain: the Nth consecutive plunge bounce (1-based) deals
## 1.0x, 1.5x, 2.0x... capped at cfg.pogo_chain_max_mult.
static func pogo_multiplier(chain: int, cfg: TuningConfig) -> float:
	return minf(1.0 + float(maxi(chain - 1, 0)) * cfg.pogo_chain_step_bonus, cfg.pogo_chain_max_mult)

## Combo step is 0-based; out-of-range steps deal 0 (fail-closed).
static func combo_damage(step: int, cfg: TuningConfig) -> int:
	if step < 0 or step >= cfg.combo_damage.size():
		return 0
	return cfg.combo_damage[step]

## Spirit auto-reforge (pure): bank gained spirits; while the bank covers
## the threshold and the tier can still rise, consume and count an upgrade
## (overflow carries forward). GOLD banks without consuming; DEAD never
## upgrades. Returns {"spirits": remaining, "upgrades": count}.
static func apply_spirits(current_spirits: int, gained: int, armor_tier: int, cfg: TuningConfig) -> Dictionary:
	var spirits: int = current_spirits + maxi(gained, 0)
	var upgrades: int = 0
	if cfg.spirits_per_armor_upgrade > 0:
		var tier: int = armor_tier
		while spirits >= cfg.spirits_per_armor_upgrade and tier < ArmorState.Tier.GOLD and tier != ArmorState.Tier.DEAD:
			spirits -= cfg.spirits_per_armor_upgrade
			upgrades += 1
			tier += 1
	return {"spirits": spirits, "upgrades": upgrades}

## Unbanked gold lost on death (the other half drops at the grave marker).
static func gold_kept_on_death(unbanked: int, cfg: TuningConfig) -> int:
	if unbanked <= 0:
		return 0
	return int(floor(float(unbanked) * (1.0 - cfg.death_gold_drop_fraction)))
