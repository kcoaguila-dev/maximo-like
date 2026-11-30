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
	p.swing_performed.connect(func(step: int) -> void:
		if p.fsm.current_name == "heavy_chop":
			am.play("heavy_swing", 0.95)
		elif step >= 0 and step < SWING_PITCH.size():
			am.play("swing", SWING_PITCH[step])
		else:
			am.play("swing"))
	p.spin_slash_performed.connect(func(_pos: Vector3) -> void: am.play("heavy_swing"))
	p.shield_thrown.connect(func() -> void: am.play("shield_throw"))
	p.hit_landed.connect(func(_pos: Vector3, heavy: bool, plunge: bool) -> void:
		# A hit that just pushed its target to <= 50% HP crunches
		# +12% higher — damaged() fires inside take_hit, hit_landed
		# right after, same physics frame.
		var mult: float = 1.12 if am._low_hp_frame == Engine.get_physics_frames() else 1.0
		am.play("hit_heavy" if (heavy or plunge) else "hit_bone", mult))
	p.plunge_bounced.connect(func(_pos: Vector3) -> void: am.play("plunge_bounce"))
	p.shield_blocked.connect(func(_pos: Vector3, broken: bool) -> void:
		am.play("shield_break" if broken else "shield_clang"))
	p.parry_landed.connect(func(_pos: Vector3) -> void: am.play("parry"))
	p.armor_changed.connect(func(tier: int, _hp: int) -> void:
		if am._last_tier >= 0 and tier < am._last_tier:
			am.play("armor_strip")
		elif am._last_tier >= 0 and tier > am._last_tier:
			am.play("armor_upgrade")
		am._last_tier = tier)

static func connect_enemy(am, e) -> void:
	if e.has_signal("slam_impacted"):
		e.slam_impacted.connect(func(_pos: Vector3) -> void: am.play("warden_slam"))
	if e.has_signal("damaged"):
		e.damaged.connect(am._on_enemy_damaged)
	if e.has_signal("hit_blocked"):
		e.hit_blocked.connect(func(_pos: Vector3, broke: bool) -> void:
			am.play("shield_break" if broke else "shield_clang"))
	if e.has_signal("attack_started"):
		# The Warden (slam_impacted is his alone) swings deeper.
		var pitch: float = 0.7 if e.has_signal("slam_impacted") else 1.0
		e.attack_started.connect(func(_v: int) -> void: am.play("enemy_attack", pitch))
	if e.has_signal("died"):
		e.died.connect(func(_e) -> void: am.play("enemy_die"))
	if e.has_signal("spat"):
		e.spat.connect(func() -> void: am.play("spitter_cast"))
	if e.has_signal("swoop_started"):
		e.swoop_started.connect(func() -> void: am.play("crow_swoop"))
