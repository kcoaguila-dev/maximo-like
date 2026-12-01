class_name AudioHooks
extends RefCounted
## Signal hookup table for AudioManager (split out to keep the
## manager lean). Pure wiring: every connection plays cues on the
## manager; nothing here reads or mutates gameplay state beyond
## the signal payloads. Used for scene-placed actors AND for
## late-spawned enemies via AudioManager.hook_enemy().

const SWING_PITCH: Array = [0.95, 1.05, 1.15]

static func connect_player(am, p) -> void:
	am._player = p
	am._last_tier = p.armor.tier
	# Voice barks share one cooldown clock per actor: a bark never
	# talks over the previous one, and pitch wobbles subtly so
	# repeats never sound sampled-identical.
	var bark_state := {"t": -9.0}
	var bark := func(cue: String, cd: float = 0.3) -> void:
		var now: float = Time.get_ticks_msec() / 1000.0
		if now - float(bark_state["t"]) < cd:
			return
		bark_state["t"] = now
		am.play(cue, randf_range(0.94, 1.06))
	p.swing_performed.connect(func(step: int) -> void:
		# The bark is called BEFORE the whoosh so cue-log readers
		# still see the swing itself as the signal's headline cue.
		if p.fsm.current_name == "heavy_chop":
			bark.call("hero_heavy", 0.4)
			am.play("heavy_swing", 0.95)
		elif step >= 0 and step < SWING_PITCH.size():
			# "hah!" — always on combo steps 2/3, coin-flip on 1.
			if step > 0 or randf() < 0.5:
				bark.call("hero_swing")
			am.play("swing", SWING_PITCH[step])
		else:
			am.play("swing"))
	p.spin_slash_performed.connect(func(_pos: Vector3) -> void:
		bark.call("hero_heavy", 0.4)
		am.play("heavy_swing"))
	p.shield_thrown.connect(func() -> void: am.play("shield_throw"))
	p.hit_landed.connect(func(_pos: Vector3, heavy: bool, plunge: bool) -> void:
		# A hit that just pushed its target to <= 50% HP crunches
		# +12% higher — damaged() fires inside take_hit, hit_landed
		# right after, same physics frame.
		var mult: float = 1.12 if am._low_hp_frame == Engine.get_physics_frames() else 1.0
		am.play("hit_heavy" if (heavy or plunge) else "hit_bone", mult))
	p.plunge_bounced.connect(func(_pos: Vector3) -> void:
		am.play("plunge_bounce")
		bark.call("hero_heavy", 0.4))
	# Death toll: the belfry bell pitched down to a solemn 0.65x,
	# under the hero's defeat groan.
	p.died.connect(func() -> void:
		am.play("bell_chime", 0.65)
		bark.call("hero_death", 1.0))
	if p.has_signal("relic_acquired"):
		p.relic_acquired.connect(func(_id: String) -> void: am.play("armor_upgrade"))
	if p.has_signal("life_gained"):
		p.life_gained.connect(func() -> void: am.play("pickup", 1.25))
	# The four headline verbs that used to be silent: the storm
	# chain crackles, the quake slams, a new checkpoint chimes
	# warm, and game over tolls lower than an ordinary death.
	p.storm_arc.connect(func(_from: Vector3, _to: Vector3) -> void:
		am.play("zap", randf_range(1.05, 1.25)))
	p.quake_performed.connect(func(_pos: Vector3) -> void:
		am.play("warden_slam", 1.15))
	p.checkpoint_set.connect(func(_pos: Vector3) -> void:
		am.play("armor_upgrade", 1.1))
	p.game_over.connect(func() -> void:
		am.play("bell_chime", 0.55))
	p.shield_blocked.connect(func(_pos: Vector3, broken: bool) -> void:
		am.play("shield_break" if broken else "shield_clang"))
	# Soul Weapon (Part 1): the draw scrapes steel; the completed
	# draw answers with a low soul chime; sheathing clicks home.
	if p.has_signal("soul_draw_started"):
		p.soul_draw_started.connect(func() -> void: am.play("soul_draw"))
	if p.has_signal("soul_weapon_drawn"):
		p.soul_weapon_drawn.connect(func() -> void: am.play("bell_chime", 0.5))
	if p.has_signal("soul_weapon_sheathed"):
		p.soul_weapon_sheathed.connect(func() -> void: am.play("shield_clang", 0.8))
	# Belfry key (Part 2): the Captain's key lands with a bright
	# chime, pitched above the draw's low soul toll.
	if p.has_signal("gate_key_acquired"):
		p.gate_key_acquired.connect(func() -> void: am.play("bell_chime", 1.2))
	p.parry_landed.connect(func(_pos: Vector3) -> void: am.play("parry"))
	p.armor_changed.connect(func(tier: int, _hp: int) -> void:
		if am._last_tier >= 0 and tier < am._last_tier:
			am.play("armor_strip")
			bark.call("hero_hurt", 0.35)
		elif am._last_tier >= 0 and tier > am._last_tier:
			am.play("armor_upgrade")
		am._last_tier = tier)

static func connect_enemy(am, e) -> void:
	# Lambda-heavy wiring cannot is_connected its way out of a
	# double hook - a meta flag does it instead (stage lockdown
	# and ambush graves can offer the same enemy twice).
	if e.has_meta("audio_hooked"):
		return
	e.set_meta("audio_hooked", true)
	if e.has_signal("slam_impacted"):
		e.slam_impacted.connect(func(_pos: Vector3) -> void: am.play("warden_slam"))
	if e.has_signal("damaged"):
		e.damaged.connect(am._on_enemy_damaged)
	if e.has_signal("hit_blocked"):
		e.hit_blocked.connect(func(_pos: Vector3, broke: bool) -> void:
			am.play("shield_break" if broke else "shield_clang"))
	# Per-enemy bark clock (same anti-overlap rule as the hero's).
	var ebark_state := {"t": -9.0}
	var ebark := func(cue: String, cd: float = 0.35) -> void:
		var now: float = Time.get_ticks_msec() / 1000.0
		if now - float(ebark_state["t"]) < cd:
			return
		ebark_state["t"] = now
		am.play(cue, randf_range(0.94, 1.06))
	if e.has_signal("aggroed"):
		e.aggroed.connect(func() -> void: ebark.call("skel_aggro", 1.0))
	# The Warden (slam_impacted is his alone) swings deeper.
	var pitch: float = 0.7 if e.has_signal("slam_impacted") else 1.0
	var is_warden: bool = e.has_signal("slam_impacted")
	var is_skel: bool = e is CryptSkeleton or e is ShieldedBoneguard
	if e.has_signal("attack_started"):
		# Barks ride the windup start: the bark IS the tell.
		e.attack_started.connect(func(v: int) -> void:
			if is_warden:
				# Roar telegraphs the Slam and the Whirlwind.
				if v == 1 or v == 2:
					ebark.call("warden_roar", 0.8)
			elif is_skel:
				ebark.call("skel_attack"))
	if e.has_signal("struck"):
		# The swing whoosh rides struck — it fires at the strike
		# moment (windup end / strike-phase start), synced with
		# the swing's visual apex, not ~0.5 s early at windup
		# start. The Warden's slam has no struck; its impact
		# speaks through slam_impacted -> warden_slam instead.
		e.struck.connect(func(_radius: float, _spin: bool) -> void:
			am.play("enemy_attack", pitch))
	if e.has_signal("died"):
		e.died.connect(func(_e) -> void: am.play("enemy_die"))
	if e.has_signal("spat"):
		e.spat.connect(func() -> void: am.play("spitter_cast"))
	if e.has_signal("swoop_started"):
		e.swoop_started.connect(func() -> void: am.play("crow_swoop"))
