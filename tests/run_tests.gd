extends SceneTree
## Dependency-free headless test runner (see docs/CONTROL_DOC.md).
## Run: godot --headless --path . --script res://tests/run_tests.gd

const ArmorStateScript := preload("res://src/core/armor_state.gd")
const CombatMathScript := preload("res://src/core/combat_math.gd")
const JumpMetricsScript := preload("res://src/core/jump_metrics.gd")
const StageValidatorScript := preload("res://src/core/stage_validator.gd")
const MovementMathScript := preload("res://src/core/movement_math.gd")
const CameraMathScript := preload("res://src/core/camera_math.gd")
const StageScoreScript := preload("res://src/core/stage_score.gd")
const CameraRigScript := preload("res://src/entities/player/camera_rig.gd")
const PlayerInputScript := preload("res://src/entities/player/player_input.gd")
const CombatDirectorScript := preload("res://src/core/combat_director.gd")
const ArsenalStateScript := preload("res://src/core/arsenal_state.gd")
const DebugCueLogScript := preload("res://src/debug/debug_cue_log.gd")

## Stand-in for a registered interactable (the shrine's role):
## counts how many interact presses the player delivered.
class FakeInteractable:
	extends Node
	var hits: int = 0
	func interact() -> void:
		hits += 1

var failures: int = 0
var total: int = 0

func check(cond: bool, name: String) -> void:
	total += 1
	if cond:
		print("PASS ", name)
	else:
		failures += 1
		print("FAIL ", name)

func approx(a: float, b: float, eps: float = 0.01) -> bool:
	return absf(a - b) <= eps

func _initialize() -> void:
	var cfg: TuningConfig = load("res://config/tuning.tres")
	check(cfg != null, "tuning.tres loads")
	if cfg == null:
		_finish()
		return
	check(approx(cfg.coyote_time, 0.12) and approx(cfg.jump_buffer, 0.14), "tuning feel values")
	check(cfg.soul_weapon_max_charges == 3 and cfg.spirits_per_soul_charge == 20
			and approx(cfg.soul_draw_duration, 0.38), "tuning soul weapon values (3 charges x 20, 0.38s draw)")
	check(approx(cfg.hurt_stun_seconds, 0.28) and approx(cfg.post_hit_invuln_seconds, 0.75), "tuning hurt stun + post-hit invuln values")
	for action in ["move_left", "move_right", "move_forward", "move_back", "jump", "attack", "plunge", "guard", "shield_throw", "lock_on"]:
		check(InputMap.has_action(action) and InputMap.action_get_events(action).size() >= 2, "InputMap action bound: " + action)
	# Controller regression guard: every gameplay action must
	# carry at least one joypad event, or the pad silently dies.
	for action in ["move_left", "move_right", "move_forward", "move_back", "jump", "attack", "plunge", "guard", "shield_throw", "lock_on", "dodge", "interact"]:
		var has_joy := false
		for e in InputMap.action_get_events(action):
			if e is InputEventJoypadButton or e is InputEventJoypadMotion:
				has_joy = true
		check(has_joy, "InputMap joypad bound: " + action)

	# Norm layout: LT locks on, RT is the heavy/plunge alt.
	var lt_ok: bool = false
	for e2 in InputMap.action_get_events("lock_on"):
		if e2 is InputEventJoypadMotion and (e2 as InputEventJoypadMotion).axis == JOY_AXIS_TRIGGER_LEFT:
			lt_ok = true
	check(lt_ok, "input: LT (left trigger) also locks on - the norm")
	var rt_ok: bool = false
	for e3 in InputMap.action_get_events("plunge"):
		if e3 is InputEventJoypadMotion and (e3 as InputEventJoypadMotion).axis == JOY_AXIS_TRIGGER_RIGHT:
			rt_ok = true
	check(rt_ok, "input: RT (right trigger) also plunges/chops - the norm")

	# Soul Weapon toggle: T on keys, D-pad Right on pad —
	# the standard weapon-swap spot — never Q (plunge),
	# LT (lock-on) or Back.
	var sw_key: bool = false
	var sw_pad: bool = false
	for e4 in InputMap.action_get_events("soul_weapon_toggle"):
		if e4 is InputEventKey and (e4 as InputEventKey).physical_keycode == KEY_T:
			sw_key = true
		if e4 is InputEventJoypadButton and (e4 as InputEventJoypadButton).button_index == JOY_BUTTON_DPAD_RIGHT:
			sw_pad = true
	check(sw_key and sw_pad, "input: soul_weapon_toggle on T + joypad D-pad Right")

	# --- ArmorState ---
	var a = ArmorStateScript.new(ArmorStateScript.Tier.GOLD)
	check(a.hp(cfg) == 3, "gold hp 3")
	check(a.take_damage() == ArmorStateScript.Tier.SILVER and a.hp(cfg) == 2, "hit: gold->silver")
	check(a.take_damage() == ArmorStateScript.Tier.BOXERS and a.hp(cfg) == 1, "hit: silver->boxers")
	check(approx(a.speed_multiplier(cfg), 1.15) and approx(a.spirit_multiplier(cfg), 2.0), "boxers perks")
	check(a.take_damage() == ArmorStateScript.Tier.DEAD and a.is_dead(), "hit: boxers->dead")
	check(a.upgrade() == ArmorStateScript.Tier.DEAD, "dead cannot upgrade (fail-closed)")
	check(a.respawn() == ArmorStateScript.Tier.SILVER, "respawn in silver")
	check(a.upgrade() == ArmorStateScript.Tier.GOLD and a.upgrade() == ArmorStateScript.Tier.GOLD, "upgrade caps at gold")

	# --- CombatMath ---
	var blk: Dictionary = CombatMathScript.shield_after_block(30.0, 12.0, cfg)
	check(approx(blk["durability"], 18.0) and not blk["broken"], "shield block partial")
	var brk: Dictionary = CombatMathScript.shield_after_block(10.0, 15.0, cfg)
	check(approx(brk["durability"], 0.0) and brk["broken"], "shield breaks")
	# (Shield auto-regen was removed 2026-11-30 per Kazuo - the
	# no-regen behaviour is asserted live in run_combat.)
	# Unified shield durability (2026-12-01): throws spend the
	# bar itself; kills and parries feed it back.
	check(CombatMathScript.can_throw_shield(30.0, false), "can throw shield with durability left")
	check(not CombatMathScript.can_throw_shield(0.0, false), "cannot throw at zero durability")
	check(not CombatMathScript.can_throw_shield(20.0, true), "cannot throw with a broken shield")
	var thr: Dictionary = CombatMathScript.shield_after_throw(30.0, cfg)
	check(approx(thr["durability"], 20.0) and not thr["broken"], "throw spends shield_throw_cost durability (3 throws per full bar)")
	var thr2: Dictionary = CombatMathScript.shield_after_throw(cfg.shield_throw_cost, cfg)
	check(approx(thr2["durability"], 0.0) and thr2["broken"], "throw that empties the bar breaks the shield")
	check(approx(CombatMathScript.shield_after_restore(20.0, cfg.shield_kill_restore, false, cfg), 24.0), "kill restore adds shield_kill_restore durability")
	check(approx(CombatMathScript.shield_after_restore(28.0, cfg.shield_parry_restore, false, cfg), 30.0), "parry restore clamps at max durability")
	check(approx(CombatMathScript.shield_after_restore(0.0, cfg.shield_parry_restore, true, cfg), 0.0), "broken shield restores nothing (shrine-only repair)")
	check(approx(CombatMathScript.pogo_multiplier(1, cfg), 1.0), "pogo chain 1 = 1.0x")
	check(approx(CombatMathScript.pogo_multiplier(2, cfg), 1.5), "pogo chain 2 = 1.5x")
	check(approx(CombatMathScript.pogo_multiplier(3, cfg), 2.0), "pogo chain 3 = 2.0x")
	check(approx(CombatMathScript.pogo_multiplier(9, cfg), 2.0), "pogo multiplier capped at max")
	check(CombatMathScript.combo_damage(0, cfg) == 10 and CombatMathScript.combo_damage(2, cfg) == 14, "combo damage steps")
	check(CombatMathScript.combo_damage(3, cfg) == 0, "combo out-of-range deals 0 (fail-closed)")
	check(CombatMathScript.gold_kept_on_death(101, cfg) == 50, "death keeps half gold (floor)")

	# --- RelicState ---
	var relic_rs = RelicState.new()
	var relic_hits: Array = []
	relic_rs.relic_acquired.connect(func(id: String) -> void: relic_hits.append(id))
	check(relic_rs.acquire(RelicState.FLAMEBLADE) and relic_rs.has("flameblade"), "relic: acquire + has")
	check(not relic_rs.acquire("flameblade") and relic_hits.size() == 1, "relic: duplicate acquire is a silent no-op")
	check(relic_rs.count() == 1 and relic_rs.ids() == ["flameblade"], "relic: count + ids")

	# --- Relic synergies (Phase C): has_synergy truth table ---
	var syn = RelicState.new()
	check(not syn.has_synergy(RelicState.CINDER_QUAKE) and not syn.has_synergy(RelicState.CINDER_DISC) and not syn.has_synergy(RelicState.TEMPEST_COUNTER), "synergy: none owned, none active")
	syn.acquire(RelicState.FLAMEBLADE)
	check(not syn.has_synergy(RelicState.CINDER_QUAKE) and not syn.has_synergy(RelicState.CINDER_DISC) and not syn.has_synergy(RelicState.TEMPEST_COUNTER), "synergy: flameblade alone completes nothing")
	syn.acquire(RelicState.QUAKE_PLUNGE)
	check(syn.has_synergy(RelicState.CINDER_QUAKE) and not syn.has_synergy(RelicState.CINDER_DISC) and not syn.has_synergy(RelicState.TEMPEST_COUNTER), "synergy: flameblade + quake = cinder_quake only")
	syn.acquire(RelicState.STORM_BOOMERANG)
	check(syn.has_synergy(RelicState.CINDER_DISC) and syn.has_synergy(RelicState.TEMPEST_COUNTER), "synergy: + storm completes cinder_disc and arms tempest_counter")
	var syn2 = RelicState.new()
	syn2.acquire(RelicState.STORM_BOOMERANG)
	check(syn2.has_synergy(RelicState.TEMPEST_COUNTER) and not syn2.has_synergy(RelicState.CINDER_DISC) and not syn2.has_synergy(RelicState.CINDER_QUAKE), "synergy: storm alone arms tempest_counter (parry is the other half)")
	var syn3 = RelicState.new()
	syn3.acquire(RelicState.QUAKE_PLUNGE)
	syn3.acquire(RelicState.STORM_BOOMERANG)
	check(not syn3.has_synergy(RelicState.CINDER_QUAKE) and not syn3.has_synergy(RelicState.CINDER_DISC), "synergy: quake + storm without flameblade completes no pair")

	# --- ArmorState tier cap (Phase C: the Glass Ember curse) ---
	var cap_armor = ArmorState.new()
	check(cap_armor.upgrade() == ArmorState.Tier.GOLD, "armor cap: default cap lets upgrades reach GOLD")
	cap_armor.tier = ArmorState.Tier.BOXERS
	cap_armor.tier_cap = ArmorState.Tier.BOXERS
	check(cap_armor.upgrade() == ArmorState.Tier.BOXERS, "armor cap: cursed upgrade cannot leave BOXERS")
	check(cap_armor.restore_to_silver() == ArmorState.Tier.BOXERS, "armor cap: cursed shrine restore cannot reach SILVER")
	check(cap_armor.respawn() == ArmorState.Tier.BOXERS, "armor cap: cursed respawn returns in BOXERS, not Silver")

	# --- ShrineShop ---
	var facts: Dictionary = {"armor_tier": 2, "shield_broken": false,
		"shield_durability": cfg.shield_max_durability,
		"relics": [], "lives": 3}
	check(ShrineShop.cost(ShrineShop.GOLD_ARMOR, cfg) == 50 and ShrineShop.cost(ShrineShop.EXTRA_LIFE, cfg) == 100, "shop: costs come from tuning")
	check(ShrineShop.can_buy(ShrineShop.GOLD_ARMOR, 50, facts, cfg), "shop: gold armor affordable at exactly 50")
	check(not ShrineShop.can_buy(ShrineShop.GOLD_ARMOR, 49, facts, cfg), "shop: gold armor denied at 49")
	facts["armor_tier"] = 3
	check(not ShrineShop.can_buy(ShrineShop.GOLD_ARMOR, 500, facts, cfg), "shop: gold armor sold out when already Gold")
	facts["armor_tier"] = 2
	check(not ShrineShop.can_buy(ShrineShop.SHIELD_REFILL, 100, facts, cfg), "shop: shield refill sold out when the shield is whole")
	facts["shield_broken"] = true
	check(ShrineShop.can_buy(ShrineShop.SHIELD_REFILL, 25, facts, cfg), "shop: broken shield can be repaired")
	check(ShrineShop.next_relic([]) == "flameblade" and ShrineShop.next_relic(["flameblade"]) == "storm_boomerang" and ShrineShop.next_relic(["flameblade", "storm_boomerang", "quake_plunge"]) == "", "shop: relics offered in pilgrimage order")
	facts["relics"] = ["flameblade", "storm_boomerang", "quake_plunge"]
	check(not ShrineShop.can_buy(ShrineShop.RELIC, 500, facts, cfg), "shop: relic sold out when all three owned")
	facts["lives"] = cfg.max_lives
	check(not ShrineShop.can_buy(ShrineShop.EXTRA_LIFE, 500, facts, cfg), "shop: extra life capped at max_lives (99)")
	# Glass Ember (Phase C): priced from tuning, one-time, and
	# it bars the Gold Armor offering while owned.
	facts["relics"] = []
	check(ShrineShop.cost(ShrineShop.GLASS_EMBER, cfg) == cfg.shop_cost_glass_ember, "shop: glass ember cost comes from tuning")
	check(ShrineShop.can_buy(ShrineShop.GLASS_EMBER, cfg.shop_cost_glass_ember, facts, cfg), "shop: glass ember buyable when unowned")
	check(not ShrineShop.can_buy(ShrineShop.GLASS_EMBER, cfg.shop_cost_glass_ember - 1, facts, cfg), "shop: glass ember denied below its cost")
	facts["relics"] = ["glass_ember"]
	check(not ShrineShop.can_buy(ShrineShop.GLASS_EMBER, 500, facts, cfg), "shop: glass ember is a one-time curse")
	check(not ShrineShop.can_buy(ShrineShop.GOLD_ARMOR, 500, facts, cfg), "shop: gold armor refused while the curse is owned")
	check(ShrineShop.spend_gold(30, 40, 50) == [0, 20], "shop: spend drains banked first, then unbanked")
	check(ShrineShop.spend_gold(60, 0, 50) == [10, 0], "shop: spend within banked only")
	check(ShrineShop.spend_gold(10, 10, 50) == [10, 10], "shop: unaffordable spend changes nothing")
	check(ShrineShop.spend_gold(30, 40, 0) == [30, 40], "shop: checkpoint + banking stay free (zero-cost spend is a no-op)")

	# --- JumpMetrics ---
	var h: float = JumpMetricsScript.max_jump_height(cfg.jump_velocity, cfg.gravity)
	check(approx(h, 1.4415, 0.01), "max jump height ~1.44m")
	check(approx(JumpMetricsScript.max_gap_distance(cfg.move_speed, cfg.jump_velocity, cfg.gravity), 3.968, 0.02), "max gap ~3.97m at the 6.4 run speed")
	check(JumpMetricsScript.max_jump_height(7.42, 0.0) == 0.0, "zero gravity fail-closed")
	check(JumpMetricsScript.double_jump_height(cfg.jump_velocity, cfg.double_jump_scale, cfg.gravity) > h, "double jump higher")

	# --- StageValidator (greybox gym layout must pass; impossible gap must fail) ---
	var gym: Array = [
		{"kind": "gap", "size": 2.0, "name": "gym gap A"},
		{"kind": "gap", "size": 3.0, "name": "gym gap B"},
		{"kind": "step", "size": 0.9, "name": "gym step"},
	]
	check(StageValidatorScript.validate_level(gym, cfg).is_empty(), "greybox gym layout passes validator")
	var bad: Array = [{"kind": "gap", "size": 9.0, "name": "impossible gap"}]
	check(StageValidatorScript.validate_level(bad, cfg).size() == 1, "impossible gap fails (fail-closed)")
	check(not StageValidatorScript.validate_gap(0.0, cfg)["ok"], "zero gap fails (fail-closed)")
	check(StageValidatorScript.validate_level([{"kind": "warp", "size": 1.0, "name": "x"}], cfg).size() == 1, "unknown kind fails (fail-closed)")


	# --- MovementMath / CameraMath (Phase 1) ---
	check(MovementMathScript.within_coyote(0.12, cfg) and not MovementMathScript.within_coyote(0.13, cfg), "coyote window 120ms")
	check(MovementMathScript.buffer_active(0.14, cfg) and not MovementMathScript.buffer_active(0.15, cfg), "jump buffer window 140ms")
	check(MovementMathScript.can_jump(0, true, 0.0, 0.05, cfg), "grounded jump allowed")
	check(MovementMathScript.can_jump(1, false, 0.5, 0.05, cfg), "air double jump allowed")
	check(not MovementMathScript.can_jump(2, false, 0.5, 0.05, cfg), "third jump denied (fail-closed)")
	check(not MovementMathScript.can_jump(0, true, 0.0, -1.0, cfg), "no buffer, no jump")
	check(MovementMathScript.can_mantle(0.9, cfg) and not MovementMathScript.can_mantle(1.5, cfg) and not MovementMathScript.can_mantle(0.1, cfg), "mantle rise window")
	var av: Vector3 = MovementMathScript.approach_horizontal(Vector3.ZERO, Vector3.FORWARD, cfg.move_speed, cfg.acceleration, 0.5)
	check(approx(av.z, -cfg.move_speed), "approach reaches target speed")
	check(approx(CameraMathScript.clamp_pitch(2.0, cfg), cfg.camera_pitch_max), "pitch clamped")
	check(approx(CameraMathScript.yaw_toward_point(Vector3.ZERO, Vector3(0, 0, -5)), 0.0), "lock-on yaw forward")
	check(approx(CameraMathScript.step_yaw(0.0, 1.0, 0.1), 0.1), "lock-on yaw steps at turn rate")

	# --- restore_to_silver (pure) ---
	var rs = ArmorStateScript.new(ArmorStateScript.Tier.BOXERS)
	check(rs.restore_to_silver() == ArmorStateScript.Tier.SILVER and rs.tier == ArmorStateScript.Tier.SILVER, "restore_to_silver: boxers->silver")
	var rs2 = ArmorStateScript.new(ArmorStateScript.Tier.GOLD)
	check(rs2.restore_to_silver() == ArmorStateScript.Tier.GOLD, "restore_to_silver: gold stays gold")
	var rs3 = ArmorStateScript.new(ArmorStateScript.Tier.DEAD)
	check(rs3.restore_to_silver() == ArmorStateScript.Tier.DEAD, "restore_to_silver: dead stays dead")

	# --- apply_spirits soul charge pool (pure, Part 1) ---
	# REWRITTEN: the old checks asserted spirits auto-reforge
	# armor tiers. Kazuo's no-auto-heal rule (Part 1) removes
	# that entirely — spirits now bank as Soul Weapon charges
	# and the pool caps at a full gauge (3 charges x 20 = 60).
	check(CombatMathScript.apply_spirits(0, 40, cfg) == 40, "apply_spirits: gains bank in full (no armor conversion)")
	check(CombatMathScript.apply_spirits(30, 25, cfg) == 55, "apply_spirits: pool accumulates across gains")
	check(CombatMathScript.apply_spirits(0, 200, cfg) == 60, "apply_spirits: pool caps at a full gauge (60)")
	check(CombatMathScript.apply_spirits(10, -5, cfg) == 10, "apply_spirits: negative gains ignored (fail-closed)")
	check(CombatMathScript.soul_charges(0, cfg) == 0 and CombatMathScript.soul_charges(19, cfg) == 0
			and CombatMathScript.soul_charges(20, cfg) == 1 and CombatMathScript.soul_charges(59, cfg) == 2
			and CombatMathScript.soul_charges(60, cfg) == 3, "soul_charges: whole charges floor out of the pool")

	# --- ArsenalState (pure, Part 1) ---
	var ars = ArsenalStateScript.new()
	check(ars.equipped == ArsenalStateScript.IRON_BASTARD and ars.is_unlocked(ArsenalStateScript.IRON_BASTARD),
			"arsenal: iron bastard unlocked + equipped by default")
	check(not ars.is_unlocked(ArsenalStateScript.SOUL_GREATSWORD), "arsenal: soul greatsword starts locked")
	check(not ars.equip(ArsenalStateScript.SOUL_GREATSWORD) and ars.equipped == ArsenalStateScript.IRON_BASTARD,
			"arsenal: cannot equip a locked weapon (fail-closed)")
	var iron_stats: Dictionary = ars.weapon_stats(ArsenalStateScript.IRON_BASTARD, cfg)
	check(approx(float(iron_stats["damage_mult"]), 1.3) and approx(float(iron_stats["range_bonus"]), 0.25)
			and not bool(iron_stats["shatter"]), "arsenal: iron bastard stats (1.3x, +0.25 range, guard-break heavy)")
	var gs_stats: Dictionary = ars.weapon_stats(ArsenalStateScript.SOUL_GREATSWORD, cfg)
	check(approx(float(gs_stats["damage_mult"]), 1.85) and approx(float(gs_stats["range_bonus"]), 0.65)
			and bool(gs_stats["shatter"]) and float(gs_stats["min_dot"]) < float(iron_stats["min_dot"]),
			"arsenal: soul greatsword stats (1.85x, +0.65 range, wide cleave, shatter)")
	check(ars.unlock(ArsenalStateScript.SOUL_GREATSWORD) and not ars.unlock(ArsenalStateScript.SOUL_GREATSWORD),
			"arsenal: unlock fires once, duplicate is a no-op")
	check(ars.equip(ArsenalStateScript.SOUL_GREATSWORD) and ars.equipped == ArsenalStateScript.SOUL_GREATSWORD,
			"arsenal: unlocked greatsword equips")
	# In-memory save/load round-trip (the disk path is skipped
	# headless by design, so this is the persistence contract).
	var ars2 = ArsenalStateScript.new()
	ars2.deserialize(ars.serialize())
	check(ars2.is_unlocked(ArsenalStateScript.SOUL_GREATSWORD)
			and ars2.equipped == ArsenalStateScript.SOUL_GREATSWORD,
			"arsenal: save/load round-trip preserves the greatsword unlock + equip")
	var ars3 = ArsenalStateScript.new()
	ars3.deserialize({"unlocked": [], "equipped": ArsenalStateScript.SOUL_GREATSWORD})
	check(ars3.equipped == ArsenalStateScript.IRON_BASTARD and ars3.is_unlocked(ArsenalStateScript.IRON_BASTARD),
			"arsenal: corrupt save falls back to the iron bastard (fail-closed)")

	# --- StageScore: mastery rank tiers ---
	check(StageScoreScript.compute_rank(12, 12, 4, 4, 0) == "S", "rank S: all secrets, 100% kills, no deaths")
	check(StageScoreScript.compute_rank(11, 12, 4, 4, 0) == "S", "rank S: 90%+ kills still S")
	check(StageScoreScript.compute_rank(12, 12, 4, 4, 1) == "A", "rank: one death drops S to A")
	check(StageScoreScript.compute_rank(9, 12, 3, 4, 1) == "A", "rank A: 75% secrets + 75% kills + <=1 death")
	# --- StageScore completion % (2026-12-01) ---
	check(StageScoreScript.completion_percent(12, 12, 4, 4) == 100, "completion: full clear is 100%")
	check(StageScoreScript.completion_percent(0, 12, 0, 4) == 0, "completion: nothing done is 0%")
	check(StageScoreScript.completion_percent(6, 12, 2, 4) == 50, "completion: half of each is 50%")
	check(StageScoreScript.completion_percent(14, 34, 1, 9) == 26, "completion: Kazuo's clear (14/34, 1/9) reads 26%")
	check(StageScoreScript.compute_rank(9, 12, 3, 4, 2) == "B", "rank: two deaths drops A to B")
	check(StageScoreScript.compute_rank(6, 12, 0, 4, 3) == "B", "rank B: 50% kills")
	check(StageScoreScript.compute_rank(5, 12, 4, 4, 0) == "C", "rank C: cleared under 50% kills")
	check(StageScoreScript.compute_rank(0, 0, 0, 0, 0) == "C", "rank: empty stage is C (no div by zero)")

	# --- Gamepad camera shaping: deadzone / sensitivity / invert ---
	var sh = CameraRigScript.shape_look
	check(sh.call(Vector2(0.10, 0.0), 0.15, 2.4, false, false) == Vector2.ZERO,
			"shape_look: inside deadzone reads zero")
	check(approx(sh.call(Vector2(1, 0), 0.15, 2.4, false, false).x, 2.4),
			"shape_look: full tilt = sensitivity (2.4 rad/s)")
	check(approx(sh.call(Vector2(0.575, 0), 0.15, 2.4, false, false).x, 1.2),
			"shape_look: radial rescale maps deadzone edge to 0, full to 1")
	check(approx(sh.call(Vector2(1, 0), 0.15, 2.4, true, false).x, -2.4),
			"shape_look: invert X flips yaw")
	check(approx(sh.call(Vector2(0, 1), 0.15, 2.4, false, true).y, -2.4),
			"shape_look: invert Y flips pitch")
	check(approx(sh.call(Vector2(1, 0), 0.15, 5.0, false, false).x, 5.0),
			"shape_look: sensitivity slider scales output")
	var sl = PlayerInputScript.strongest_look
	check(sl.call([Vector2(0.1, 0), Vector2(0.0, -0.8), Vector2(0.3, 0.3)]) == Vector2(0, -0.8),
			"strongest_look: the pushed pad wins across devices")
	check(sl.call([]) == Vector2.ZERO, "strongest_look: no pads reads zero")

	# --- Debug cue log: snapshot diff over AudioManager.cue_log ---
	var ne = DebugCueLogScript.new_entries
	check(ne.call([], ["a", "b"]) == ["a", "b"], "cue log diff: first snapshot takes everything")
	check(ne.call(["a", "b"], ["a", "b"]) == [], "cue log diff: unchanged snapshot yields nothing")
	check(ne.call(["a", "b"], ["a", "b", "c"]) == ["c"], "cue log diff: appended cue detected")
	check(ne.call(["a", "b", "c"], ["b", "c", "d", "e"]) == ["d", "e"],
			"cue log diff: capped log (front popped) still finds the new cues")
	check(ne.call(["x"], []) == [], "cue log diff: emptied log yields nothing")

	_scene_checks.call_deferred()

func _finish() -> void:
	print("---")
	print(total, " checks, ", failures, " failures")
	if failures == 0:
		print("ALL TESTS PASSED")
		quit(0)
	else:
		print("TESTS FAILED")
		quit(1)

## Scene-dependent checks run deferred: nodes added during
## _initialize have not run _ready yet (no viewport, no @onready).
func _scene_checks() -> void:
	# --- Auto-align: gated by GameSettings, aligns WITH movement ---
	var fake := CharacterBody3D.new()
	var rig = CameraRigScript.new()
	var arm := SpringArm3D.new()
	arm.name = "SpringArm3D"
	var shake := Node3D.new()
	shake.name = "Shake"
	var cam3 := Camera3D.new()
	cam3.name = "Camera3D"
	shake.add_child(cam3)
	arm.add_child(shake)
	rig.add_child(arm)
	fake.add_child(rig)
	root.add_child(fake)
	fake.velocity = Vector3(0, 0, -5)
	rig.yaw = 1.2
	GameSettings.auto_align_camera = false
	rig._auto_align(0.5)
	check(approx(rig.yaw, 1.2), "auto-align OFF (default): camera never moves on its own")
	GameSettings.auto_align_camera = true
	for i in 120:
		rig._auto_align(0.05)
	check(absf(rig.yaw) < 0.05, "auto-align ON: yaw eases to 0 behind -Z motion (not PI)")
	GameSettings.auto_align_camera = false
	fake.queue_free()

	# --- MenuOverlay gamepad: Start plays, A presses focused button ---
	var mo := MenuOverlay.new()
	var vig := ColorRect.new()
	vig.name = "Vignette"
	mo.add_child(vig)
	var title := PanelContainer.new()
	title.name = "Title"
	mo.add_child(title)
	var tv := VBoxContainer.new()
	tv.name = "VBox"
	title.add_child(tv)
	for nm in ["GameTitle", "Tagline", "Controls"]:
		var l := Label.new()
		l.name = nm
		tv.add_child(l)
	var play := Button.new()
	play.name = "Play"
	tv.add_child(play)
	var tsb := Button.new()
	tsb.name = "SettingsBtn"
	tv.add_child(tsb)
	var pbox := PanelContainer.new()
	pbox.name = "Pause"
	mo.add_child(pbox)
	var pv := VBoxContainer.new()
	pv.name = "VBox"
	pbox.add_child(pv)
	var pl := Label.new()
	pl.name = "PausedLabel"
	pv.add_child(pl)
	for nm in ["Resume", "SettingsBtn", "Restart"]:
		var b := Button.new()
		b.name = nm
		pv.add_child(b)
	var ch := Label.new()
	ch.name = "ControlsHead"
	pv.add_child(ch)
	var grid := GridContainer.new()
	grid.name = "ControlsGrid"
	pv.add_child(grid)
	var setp := PanelContainer.new()
	setp.name = "Settings"
	setp.set_script(load("res://src/ui/settings_panel.gd"))
	mo.add_child(setp)
	var sbody := VBoxContainer.new()
	sbody.name = "Body"
	setp.add_child(sbody)
	root.add_child(mo)
	mo._active = true
	mo._show_title()
	var ev_start := InputEventJoypadButton.new()
	ev_start.button_index = JOY_BUTTON_START
	ev_start.pressed = true
	mo._input(ev_start)
	check(not mo.title_shown and not paused, "menu: gamepad Start starts the game from title")
	var ev_start_rel := InputEventJoypadButton.new()
	ev_start_rel.button_index = JOY_BUTTON_START
	ev_start_rel.pressed = false
	mo._input(ev_start_rel)
	mo._show_title()
	play.grab_focus()
	var ev_a := InputEventJoypadButton.new()
	ev_a.button_index = JOY_BUTTON_A
	ev_a.pressed = true
	mo._input(ev_a)
	check(not mo.title_shown and not paused, "menu: gamepad A activates the focused Play button")
	# Raw poll path: button 9 (R3) must never pause; Start must;
	# A yields to _input on frames it already handled a press.
	mo._handle_pad_edges(1 << 9)
	check(not mo.pause_shown and not paused, "menu poll: button 9 (R3) never pauses the game")
	mo._handle_pad_edges(1 << JOY_BUTTON_START)
	check(mo.pause_shown and paused, "menu poll: Start pauses")
	mo._on_resume()
	mo._input(ev_start_rel)  # the poll press ends (button up)
	# Start double-delivery (the shipped "pause button does
	# nothing" bug): one physical press arrives as an _input
	# event AND as a poll edge - it must pause ONCE, not toggle
	# straight back off.
	mo._input(ev_start)
	check(mo.pause_shown and paused, "menu: Start event pauses during gameplay")
	mo._handle_pad_edges(1 << JOY_BUTTON_START)
	check(mo.pause_shown and paused, "menu: poll echo of the same Start press does not unpause")
	mo._input(ev_start_rel)
	mo._handle_pad_edges(1 << JOY_BUTTON_START)
	check(not mo.pause_shown and not paused, "menu: fresh Start press after release resumes")
	mo._input(ev_start_rel)
	mo._show_title()
	play.grab_focus()
	mo._joy_input_frame = Engine.get_process_frames()
	mo._handle_pad_edges(1 << JOY_BUTTON_A)
	check(mo.title_shown and paused, "menu poll: A suppressed when _input handled this frame")
	mo._joy_input_frame = -1
	mo._handle_pad_edges(1 << JOY_BUTTON_A)
	check(not mo.title_shown and not paused, "menu poll: A presses focused Play when _input is silent")
	mo.queue_free()

	# --- Animation tables: hero combo steps + enemy pattern clips ---
	check(PlayerInputScript.RAW_BUTTONS["jump"] == JOY_BUTTON_A
			and PlayerInputScript.RAW_BUTTONS["attack"] == JOY_BUTTON_X,
			"raw pad layer: face buttons use the standard indices")

	# --- Unpause button bleed (2026-12-02): the button held to
	# click PLAY/Resume (Cross/Space) is still down when the
	# tree unpauses; sync_held() snapshots it into _prev so the
	# first gameplay poll sees no rising edge. Only a physical
	# release + fresh press may fire again. (Headless: no pads
	# connected, so _down reads the InputMap layer that
	# Input.action_press drives.)
	var bleed = PlayerInputScript.new()
	Input.action_press("jump")
	bleed.sync_held()
	check(not bleed._just("jump"), "unpause bleed: jump held across unpause does not fire")
	check(not bleed._just("jump"), "unpause bleed: still held on the next poll, still no edge")
	Input.action_release("jump")
	check(not bleed._just("jump"), "unpause bleed: the release itself does not fire")
	Input.action_press("jump")
	check(bleed._just("jump"), "unpause bleed: fresh press after release fires again")
	Input.action_release("jump")
	bleed._just("jump")
	# Pure helpers: mark_held / sync_held_from set the same
	# guard without touching global Input state.
	var bleed2 = PlayerInputScript.new()
	bleed2.mark_held("dodge")
	check(bool(bleed2._prev.get("dodge", false)), "unpause bleed: mark_held snapshots dodge as held")
	bleed2.sync_held_from({"attack": true, "guard": false})
	check(bool(bleed2._prev.get("attack", false))
			and not bool(bleed2._prev.get("guard", false)),
			"unpause bleed: sync_held_from marks only the down actions")

	# --- Cross-to-interact context split (player_input + controller) ---
	var jpi = PlayerInputScript.jump_press_interacts
	check(jpi.call(true, true), "interact split: prompt up + grounded -> the jump press interacts")
	check(not jpi.call(true, false), "interact split: airborne press always jumps (stale prompt cannot eat it)")
	check(not jpi.call(false, true), "interact split: no prompt -> the press jumps")
	check(not jpi.call(false, false), "interact split: no prompt + airborne -> the press jumps")
	var ip = load("res://src/entities/player/player.tscn").instantiate()
	root.add_child(ip)
	var fake_ix = FakeInteractable.new()
	root.add_child(fake_ix)
	check(not ip.interact_prompt_active() and not ip.do_interact_press() and fake_ix.hits == 0,
			"interact delivery: no registration -> press is not an interact")
	ip.register_interactable(fake_ix)
	check(ip.interact_prompt_active(), "interact delivery: registration raises the prompt state")
	ip.jump_buffer_age = -1.0
	check(ip.do_interact_press() and fake_ix.hits == 1, "interact delivery: press fires the interactable once")
	check(ip.jump_buffer_age < 0.0, "interact delivery: the press did not buffer a jump")
	# Controller half of the bleed fix: NOTIFICATION_UNPAUSED
	# clears every stale input buffer, so nothing queued
	# before the pause can fire on the first live frame.
	ip.jump_buffer_age = 0.0
	ip.attack_buffered = true
	ip.heavy_buffered = true
	ip.dodge_buffered = true
	ip.plunge_requested = true
	ip._notification(Node.NOTIFICATION_UNPAUSED)
	check(ip.jump_buffer_age < 0.0 and not ip.attack_buffered and not ip.heavy_buffered
			and not ip.dodge_buffered and not ip.plunge_requested,
			"unpause bleed: NOTIFICATION_UNPAUSED clears stale input buffers")
	check(not ip.interact_prompt_active() and not ip.do_interact_press() and fake_ix.hits == 1,
			"interact delivery: registration consumed - the next press jumps normally")
	ip.register_interactable(fake_ix)
	ip.unregister_interactable(fake_ix)
	check(not ip.interact_prompt_active() and not ip.do_interact_press() and fake_ix.hits == 1,
			"interact delivery: walking away (unregister) disarms the split")
	ip.do_jump_press()
	check(ip.jump_buffer_age == 0.0, "interact delivery: prompt-free do_jump_press still buffers the jump")
	fake_ix.queue_free()
	ip.queue_free()
	var hero_p = load("res://src/entities/player/player.tscn").instantiate()
	root.add_child(hero_p)
	var ha = hero_p.get_node("HeroAnim")
	hero_p.fsm.current_name = "melee"
	var combo_clips: Array = []
	for step in 3:
		hero_p.combo_step = step
		combo_clips.append(ha._desired())
	check(combo_clips == ["1H_Melee_Attack_Slice_Horizontal",
			"1H_Melee_Attack_Slice_Diagonal", "2H_Melee_Attack_Chop"],
			"hero combo: steps 1/2/3 = horizontal / diagonal / heavy chop")
	hero_p.fsm.current_name = "heavy_chop"
	check(ha._desired() == "2H_Melee_Attack_Chop", "hero: heavy_chop state maps to the 2H overhead chop")
	var knight_ap: AnimationPlayer = hero_p.get_node("BodyPivot/Visual/Knight/AnimationPlayer")
	var hero_missing: Array = []
	for c in ["2H_Melee_Attack_Spin", "Throw", "Block_Attack", "Block_Hit",
			"Dodge_Backward", "Dodge_Left", "Dodge_Right", "Jump_Land",
			"Hit_A", "Hit_B", "Death_A", "1H_Melee_Attack_Stab"]:
		if not knight_ap.has_animation(c):
			hero_missing.append(c)
	check(hero_missing.is_empty(), "hero: all event clips exist in Knight.glb")
	# Swing timing sync: melee clips squeeze into the 0.34 s combo
	# window (speed_scale > 1.5); locomotion resets to 1.0.
	hero_p.fsm.current_name = "melee"
	hero_p.combo_step = 0
	ha._process(0.016)
	check(ha.ap.speed_scale > 1.5, "hero anim: melee swing speed-synced to the combo window")
	hero_p.fsm.current_name = "locomotion"
	hero_p.velocity = Vector3.ZERO
	ha._process(0.016)
	check(ha.ap.current_animation == "Idle" and ha.ap.speed_scale == 1.0,
			"hero anim: locomotion resets speed_scale to 1.0")
	hero_p.queue_free()
	var tables: Dictionary = {"crypt_skeleton": [0, 1], "shielded_boneguard": [0, 1],
			"bell_tower_warden": [0, 1, 2], "grave_spitter": [0]}
	for scene_name in tables:
		var en = load("res://src/entities/enemies/" + scene_name + ".tscn").instantiate()
		root.add_child(en)
		var eap: AnimationPlayer = en.get_node("Visual/AnimationPlayer")
		var clips: Array = []
		for v in tables[scene_name]:
			clips.append(en.attack_clip(v))
		var distinct: bool = true
		for c in clips:
			if clips.count(c) > 1:
				distinct = false
		check(distinct, scene_name + ": attack pattern clips are distinct")
		var miss: Array = []
		for c in clips + [en.death_clip(), "Hit_A", "Hit_B"]:
			if not eap.has_animation(c):
				miss.append(c)
		check(miss.is_empty(), scene_name + ": attack/hit/death clips exist in its GLB")
		en.queue_free()

	# Enemy attack sync: clip speed follows cur_telegraph (apex at
	# the hit frame), then locomotion resets speed_scale to 1.0.
	var sk_a = load("res://src/entities/enemies/crypt_skeleton.tscn").instantiate()
	root.add_child(sk_a)
	var ea = sk_a._anim_driver
	sk_a.cur_telegraph = 0.42
	sk_a.attack_started.emit(0)
	var sp1: float = ea.ap.speed_scale
	check(sp1 > 1.15, "enemy anim: attack clip sped up so its apex meets the telegraph")
	sk_a.cur_telegraph = 0.84
	sk_a.attack_started.emit(0)
	check(ea.ap.speed_scale < sp1 * 0.75, "enemy anim: doubling the telegraph slows the clip proportionally")
	ea._oneshot_left = 0.0
	ea._process(0.016)
	check(ea.ap.speed_scale == 1.0, "enemy anim: locomotion resets speed_scale to 1.0")
	sk_a.queue_free()

	# --- CombatDirector (Phase B): windup token rules ---
	var cfg: TuningConfig = load("res://config/tuning.tres")
	var dir1 = CombatDirectorScript.new()
	var ea1 := RefCounted.new()
	var ea2 := RefCounted.new()
	var ea3 := RefCounted.new()
	check(dir1.try_acquire(ea1, cfg), "director: first attacker takes a token")
	check(dir1.try_acquire(ea2, cfg), "director: second attacker takes a token")
	check(not dir1.try_acquire(ea3, cfg), "director: third attacker is refused at the cap (2)")
	check(dir1.try_acquire(ea1, cfg), "director: re-acquiring while holding still succeeds")
	check(dir1.attacker_count() == 2, "director: count tracks holders")
	dir1.release(ea1)
	check(dir1.try_acquire(ea3, cfg), "director: a released token frees a seat")
	var dir2 = CombatDirectorScript.new()
	check(dir2.try_acquire(ea1, cfg) and dir2.attacker_count() == 1, "director: a lone enemy always gets a token")

	# --- Combo cadence + plunge magnetism (Phase B; cadence
	# rebalanced 2026-12-01 at Kazuo's playtest: Square chained
	# too fast and Triangle at 0.52 s made Square pointless — the
	# light chain slowed a step, the chop became a committed
	# 0.85 s / 30 dmg swing, and Heavy -> Light mixing was added) ---
	check(cfg.combo_durations == [0.3, 0.32, 0.48] and cfg.combo_active_starts == [0.07, 0.08, 0.16]
			and cfg.combo_active_ends == [0.16, 0.17, 0.27] and cfg.combo_ranges == [2.0, 2.1, 2.4],
			"combo cadence arrays live in tuning")
	check(cfg.heavy_chop_duration == 0.85 and cfg.heavy_chop_active_at == 0.4
			and cfg.heavy_chop_active_end == 0.5 and cfg.heavy_chop_damage == 30,
			"heavy chop is a slow committed swing (tuning)")
	var mv1: Vector3 = MovementMathScript.plunge_magnet_velocity(Vector3(0, 5, 0), Vector3(1.5, 0, 0), 6.0, 1.0 / 60.0)
	check(mv1.x > 0.0 and approx(mv1.z, 0.0) and mv1.length() <= 6.01, "plunge magnet: steers toward the target at capped speed")
	check(MovementMathScript.plunge_magnet_velocity(Vector3(2, 5, 2), Vector3(2, 0, 2), 6.0, 1.0 / 60.0) == Vector3.ZERO,
			"plunge magnet: zero when already on top of the target")
	var mv3: Vector3 = MovementMathScript.plunge_magnet_velocity(Vector3(0, 5, 0), Vector3(0.05, 0, 0), 6.0, 1.0 / 60.0)
	check(mv3.length() * (1.0 / 60.0) <= 0.051, "plunge magnet: one frame never overshoots the target")

	_finish()
