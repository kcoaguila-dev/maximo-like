class_name PlayerVitals
extends RefCounted
## Player bookkeeping (Phase E split of player_controller.gd):
## armor tiers, lives, gold (banked/unbanked), spirits and the
## shrine offerings that mutate them. Static helpers taking the
## controller; PlayerController keeps one-line delegators with
## the original names, and every signal still emits from the
## controller itself.

## Aggressive play feeds the shield back (unified durability):
## melee kills and timed parries restore durability through the
## pure rule - clamped to max, and nothing while broken (repairs
## stay shrine-only). Emits shield_changed only on a real change.
static func restore_shield(p, amount: float) -> void:
	var after: float = CombatMath.shield_after_restore(p.shield_durability, amount, p.shield_broken, p.cfg)
	if after == p.shield_durability:
		return
	p.shield_durability = after
	p.shield_changed.emit(p.shield_durability, p.shield_broken)

## Spirits bank into the Soul Weapon charge pool (Part 1) and
## NEVER touch armor: kills do not heal. Armor recovery is
## deliberate only — shrine restore, shop offering, pickups.
static func add_spirits(p, n: int) -> void:
	# Glass Ember curse: spirit gains double (they charge the
	# Soul Weapon faster; they still never raise the tier).
	if n > 0 and p.relics != null and p.relics.has(RelicState.GLASS_EMBER):
		n = int(round(float(n) * p.cfg.glass_ember_gain_mult))
	p.spirits = CombatMath.apply_spirits(p.spirits, n, p.cfg)
	p.spirits_changed.emit(p.spirits)

static func grant_relic(p, relic_id: String) -> void:
	if p.relics != null:
		var fresh: bool = p.relics.acquire(relic_id)
		# Glass Ember (Phase C): the curse lands the moment it
		# is taken — armor is capped at EMBER and any finer
		# armor is stripped on the spot.
		if fresh and relic_id == RelicState.GLASS_EMBER:
			p.armor.tier_cap = ArmorState.Tier.BOXERS
			if p.armor.tier > ArmorState.Tier.BOXERS:
				p.armor.tier = ArmorState.Tier.BOXERS
				p.armor_changed.emit(p.armor.tier, p.armor.hp(p.cfg))
		PlayerRelics.apply_visuals(p)

## Extra life (alcove 1-UP chest): capped at cfg.max_lives.
static func add_life(p) -> void:
	if p.lives >= p.cfg.max_lives:
		return
	p.lives += 1
	p.lives_changed.emit(p.lives, p.cfg.max_lives)
	p.life_gained.emit()

static func add_gold(p, n: int) -> void:
	# Glass Ember curse: gold gains double.
	if n > 0 and p.relics != null and p.relics.has(RelicState.GLASS_EMBER):
		n = int(round(float(n) * p.cfg.glass_ember_gain_mult))
	p.unbanked_gold += n
	p.gold_changed.emit(p.unbanked_gold)

## Belfry key (Part 2): claimed from the Crypt Captain's drop.
## Survives checkpoint respawns (respawn never touches it);
## a stage reload builds a fresh knight who does not have it.
static func acquire_gate_key(p) -> void:
	if p.has_gate_key:
		return
	p.has_gate_key = true
	p.gate_key_acquired.emit()

static func bank_gold(p) -> void:
	p.banked_gold += p.unbanked_gold
	p.unbanked_gold = 0
	p.gold_changed.emit(p.unbanked_gold)

## Shrine recovery: restore armor up to the Silver baseline (never
## demotes Gold). Chip damage is no longer permanent until death.
static func restore_armor(p) -> void:
	var before: int = p.armor.tier
	p.armor.restore_to_silver()
	if p.armor.tier != before:
		p.armor_changed.emit(p.armor.tier, p.armor.hp(p.cfg))

## One-tier armor upgrade (armor pickup / relic grave only —
## spirits no longer reforge armor, Part 1).
static func upgrade_armor(p) -> void:
	var before: int = p.armor.tier
	p.armor.upgrade()
	if p.armor.tier != before:
		p.armor_changed.emit(p.armor.tier, p.armor.hp(p.cfg))

static func repair_shield(p) -> void:
	p.shield_broken = false
	p.shield_durability = p.cfg.shield_max_durability
	p.shield_changed.emit(p.shield_durability, p.shield_broken)

## Facts snapshot for the pure ShrineShop.can_buy.
static func shrine_facts(p) -> Dictionary:
	return {"armor_tier": p.armor.tier, "shield_broken": p.shield_broken,
		"shield_durability": p.shield_durability,
		"relics": p.relics.ids(), "lives": p.lives}

## Applies a bought shrine offering (ShrineShop priced and
## validated it; gold is spent by the shop UI). Returns success.
static func apply_shrine_offering(p, item_id: String) -> bool:
	match item_id:
		ShrineShop.GOLD_ARMOR:
			p.armor.tier = ArmorState.Tier.GOLD
			p.armor_changed.emit(p.armor.tier, p.armor.hp(p.cfg))
		ShrineShop.SHIELD_REFILL:
			repair_shield(p)
		ShrineShop.RELIC:
			var next: String = ShrineShop.next_relic(p.relics.ids())
			if next == "":
				return false
			grant_relic(p, next)
		ShrineShop.EXTRA_LIFE:
			if p.lives >= p.cfg.max_lives:
				return false
			add_life(p)
		ShrineShop.GLASS_EMBER:
			grant_relic(p, RelicState.GLASS_EMBER)
			return p.relics.has(RelicState.GLASS_EMBER)
		_:
			return false
	return true
