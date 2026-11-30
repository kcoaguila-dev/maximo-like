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
	check(approx(CombatMathScript.throw_charge_after_event(0.0, "kill", cfg), 0.5), "throw charge: kill +0.5")
	check(approx(CombatMathScript.throw_charge_after_event(2.9, "bounce", cfg), 3.0), "throw charge clamps at max charges")
	check(approx(CombatMathScript.throw_charge_after_event(1.0, "taunt", cfg), 1.0), "throw charge unknown event grants 0 (fail-closed)")
	check(CombatMathScript.can_throw_shield(1.0, false), "can throw shield at 1 charge")
	check(not CombatMathScript.can_throw_shield(0.5, false), "cannot throw below 1 charge")
	check(not CombatMathScript.can_throw_shield(2.0, true), "cannot throw with a broken shield")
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
		"throw_charges": float(cfg.throw_max_charges), "relics": [], "lives": 3}
	check(ShrineShop.cost(ShrineShop.GOLD_ARMOR, cfg) == 50 and ShrineShop.cost(ShrineShop.EXTRA_LIFE, cfg) == 100, "shop: costs come from tuning")
	check(ShrineShop.can_buy(ShrineShop.GOLD_ARMOR, 50, facts, cfg), "shop: gold armor affordable at exactly 50")
	check(not ShrineShop.can_buy(ShrineShop.GOLD_ARMOR, 49, facts, cfg), "shop: gold armor denied at 49")
	facts["armor_tier"] = 3
	check(not ShrineShop.can_buy(ShrineShop.GOLD_ARMOR, 500, facts, cfg), "shop: gold armor sold out when already Gold")
	facts["armor_tier"] = 2
	check(not ShrineShop.can_buy(ShrineShop.SHIELD_REFILL, 100, facts, cfg), "shop: shield refill sold out when shield + charges are full")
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

	# --- apply_spirits auto-reforge (pure) ---
	var r1: Dictionary = CombatMathScript.apply_spirits(0, 40, ArmorStateScript.Tier.BOXERS, cfg)
	check(int(r1["upgrades"]) == 1 and int(r1["spirits"]) == 0, "apply_spirits: 40 in boxers = 1 upgrade, 0 left")
	var r2: Dictionary = CombatMathScript.apply_spirits(30, 25, ArmorStateScript.Tier.SILVER, cfg)
	check(int(r2["upgrades"]) == 1 and int(r2["spirits"]) == 15, "apply_spirits: overflow carries forward")
	var r3: Dictionary = CombatMathScript.apply_spirits(0, 200, ArmorStateScript.Tier.BOXERS, cfg)
	check(int(r3["upgrades"]) == 2 and int(r3["spirits"]) == 120, "apply_spirits: capped at gold (2 upgrades max)")
	var r4: Dictionary = CombatMathScript.apply_spirits(10, 50, ArmorStateScript.Tier.GOLD, cfg)
	check(int(r4["upgrades"]) == 0 and int(r4["spirits"]) == 60, "apply_spirits: gold banks without consuming")
	var r5: Dictionary = CombatMathScript.apply_spirits(0, 100, ArmorStateScript.Tier.DEAD, cfg)
	check(int(r5["upgrades"]) == 0 and int(r5["spirits"]) == 100, "apply_spirits: dead never upgrades")

	# --- StageScore: mastery rank tiers ---
	check(StageScoreScript.compute_rank(12, 12, 4, 4, 0) == "S", "rank S: all secrets, 100% kills, no deaths")
	check(StageScoreScript.compute_rank(11, 12, 4, 4, 0) == "S", "rank S: 90%+ kills still S")
	check(StageScoreScript.compute_rank(12, 12, 4, 4, 1) == "A", "rank: one death drops S to A")
	check(StageScoreScript.compute_rank(9, 12, 3, 4, 1) == "A", "rank A: 75% secrets + 75% kills + <=1 death")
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

	# --- Combo cadence + plunge magnetism (Phase B) ---
	check(cfg.combo_durations == [0.26, 0.28, 0.44] and cfg.combo_active_starts == [0.06, 0.07, 0.14]
			and cfg.combo_active_ends == [0.14, 0.15, 0.24] and cfg.combo_ranges == [2.0, 2.1, 2.4],
			"combo cadence arrays live in tuning")
	var mv1: Vector3 = MovementMathScript.plunge_magnet_velocity(Vector3(0, 5, 0), Vector3(1.5, 0, 0), 6.0, 1.0 / 60.0)
	check(mv1.x > 0.0 and approx(mv1.z, 0.0) and mv1.length() <= 6.01, "plunge magnet: steers toward the target at capped speed")
	check(MovementMathScript.plunge_magnet_velocity(Vector3(2, 5, 2), Vector3(2, 0, 2), 6.0, 1.0 / 60.0) == Vector3.ZERO,
			"plunge magnet: zero when already on top of the target")
	var mv3: Vector3 = MovementMathScript.plunge_magnet_velocity(Vector3(0, 5, 0), Vector3(0.05, 0, 0), 6.0, 1.0 / 60.0)
	check(mv3.length() * (1.0 / 60.0) <= 0.051, "plunge magnet: one frame never overshoots the target")

	_finish()
