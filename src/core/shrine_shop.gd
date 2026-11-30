class_name ShrineShop
extends RefCounted
## Pure shrine-offering rules (zero Node deps): what the four
## offerings cost, whether one can be bought right now, which
## relic comes next, and how gold is spent (banked first, then
## unbanked). Checkpoints, banking and saves are NEVER sold —
## they stay free shrine services; this only prices offerings.

const GOLD_ARMOR := "gold_armor"
const SHIELD_REFILL := "shield_refill"
const RELIC := "relic"
const EXTRA_LIFE := "extra_life"
const GLASS_EMBER := "glass_ember"
const ITEMS: Array = [GOLD_ARMOR, SHIELD_REFILL, RELIC, EXTRA_LIFE, GLASS_EMBER]
## Stage relics are offered in a fixed pilgrimage order.
const RELIC_ORDER: Array = ["flameblade", "storm_boomerang", "quake_plunge"]

static func cost(item_id: String, cfg: TuningConfig) -> int:
	match item_id:
		GOLD_ARMOR: return cfg.shop_cost_gold_armor
		SHIELD_REFILL: return cfg.shop_cost_shield_refill
		RELIC: return cfg.shop_cost_relic
		EXTRA_LIFE: return cfg.shop_cost_extra_life
		GLASS_EMBER: return cfg.shop_cost_glass_ember
	return 0

## The next unowned stage relic, or "" when the set is complete.
static func next_relic(owned: Array) -> String:
	for r in RELIC_ORDER:
		if not owned.has(r):
			return r
	return ""

## facts keys: armor_tier (int), shield_broken (bool),
## shield_durability (float), throw_charges (float),
## relics (Array of owned ids), lives (int).
static func can_buy(item_id: String, total_gold: int, facts: Dictionary, cfg: TuningConfig) -> bool:
	if total_gold < cost(item_id, cfg):
		return false
	match item_id:
		GOLD_ARMOR:
			# The Glass Ember curse forbids armor above EMBER:
			# the shrine will not sell what the curse forbids.
			return int(facts.get("armor_tier", 0)) < ArmorState.Tier.GOLD \
					and not (facts.get("relics", []) as Array).has(RelicState.GLASS_EMBER)
		SHIELD_REFILL:
			return bool(facts.get("shield_broken", false)) \
					or float(facts.get("shield_durability", 0.0)) < cfg.shield_max_durability \
					or float(facts.get("throw_charges", 0.0)) < float(cfg.throw_max_charges)
		RELIC:
			return next_relic(facts.get("relics", [])) != ""
		EXTRA_LIFE:
			return int(facts.get("lives", 0)) < cfg.max_lives
		GLASS_EMBER:
			return not (facts.get("relics", []) as Array).has(RelicState.GLASS_EMBER)
	return false

## Spends banked gold first, then unbanked. Returns
## [banked, unbanked] after the spend; unchanged when the total
## cannot cover the cost (fail-closed), and a zero cost (the
## free shrine services) never touches either purse.
static func spend_gold(banked: int, unbanked: int, cost: int) -> Array:
	if cost <= 0:
		return [banked, unbanked]
	if banked + unbanked < cost:
		return [banked, unbanked]
	var from_banked: int = mini(banked, cost)
	return [banked - from_banked, unbanked - (cost - from_banked)]
