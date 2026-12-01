class_name CombatMath
extends RefCounted
## Pure combat math: shield durability, pogo chains, combo damage. Static only.

## A frontal block absorbs the hit; durability drops by the incoming damage.
## Returns {durability, broken, absorbed}. Fail-closed on negative inputs.
static func shield_after_block(durability: float, incoming: float, _cfg: TuningConfig) -> Dictionary:
	var d: float = maxf(durability, 0.0)
	var dmg: float = maxf(incoming, 0.0)
	var absorbed: float = minf(d, dmg)
	var after: float = d - dmg
	return {"durability": maxf(after, 0.0), "broken": after <= 0.0 and dmg > 0.0, "absorbed": absorbed}

## Shield Boomerang (unified durability): a throw needs a working
## shield with durability left to spend - there is no separate
## charge economy anymore.
static func can_throw_shield(durability: float, shield_broken: bool) -> bool:
	return durability > 0.0 and not shield_broken

## Durability after a throw: the cost comes off the same bar
## blocking drains, clamped at 0; a throw that empties the bar
## breaks the shield. Returns {durability, broken}.
static func shield_after_throw(durability: float, cfg: TuningConfig) -> Dictionary:
	var after: float = maxf(durability, 0.0) - maxf(cfg.shield_throw_cost, 0.0)
	return {"durability": maxf(after, 0.0), "broken": after <= 0.0}

## Aggressive play restores the bar: melee kills and timed
## parries feed durability back, clamped to max. A broken shield
## restores nothing - repairs are shrine-only (fail-closed on
## negative amounts).
static func shield_after_restore(durability: float, amount: float, shield_broken: bool, cfg: TuningConfig) -> float:
	if shield_broken:
		return maxf(durability, 0.0)
	return clampf(maxf(durability, 0.0) + maxf(amount, 0.0), 0.0, cfg.shield_max_durability)

## Pogo chain: the Nth consecutive plunge bounce (1-based) deals
## 1.0x, 1.5x, 2.0x... capped at cfg.pogo_chain_max_mult.
static func pogo_multiplier(chain: int, cfg: TuningConfig) -> float:
	return minf(1.0 + float(maxi(chain - 1, 0)) * cfg.pogo_chain_step_bonus, cfg.pogo_chain_max_mult)

## Combo step is 0-based; out-of-range steps deal 0 (fail-closed).
static func combo_damage(step: int, cfg: TuningConfig) -> int:
	if step < 0 or step >= cfg.combo_damage.size():
		return 0
	return cfg.combo_damage[step]

## Soul charge pool (pure, Part 1): gained spirits bank toward
## Soul Weapon charges and NEVER touch armor — kills must not
## heal or reforge (Kazuo's no-auto-heal rule). The pool caps at
## a full gauge (max charges x spirits per charge); overflow is
## lost. Negative gains are ignored (fail-closed). Returns the
## new pool total.
static func apply_spirits(current_spirits: int, gained: int, cfg: TuningConfig) -> int:
	var cap: int = maxi(cfg.soul_weapon_max_charges * cfg.spirits_per_soul_charge, 0)
	return mini(maxi(current_spirits, 0) + maxi(gained, 0), cap)

## Whole Soul Weapon charges banked in a spirit pool (floor).
static func soul_charges(spirits: int, cfg: TuningConfig) -> int:
	if cfg.spirits_per_soul_charge <= 0:
		return 0
	return clampi(spirits / cfg.spirits_per_soul_charge, 0, maxi(cfg.soul_weapon_max_charges, 0))

## Unbanked gold lost on death (the other half drops at the grave marker).
static func gold_kept_on_death(unbanked: int, cfg: TuningConfig) -> int:
	if unbanked <= 0:
		return 0
	return int(floor(float(unbanked) * (1.0 - cfg.death_gold_drop_fraction)))
