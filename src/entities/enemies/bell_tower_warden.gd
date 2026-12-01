class_name BellTowerWarden
extends EnemyBase
## Mini-boss: slow bell-hammer slam -> expanding shockwave ring, then a
## long exposed recovery (stagger) where hits deal double damage.

const ShockwaveScene := preload("res://src/entities/enemies/shockwave.tscn")
signal boss_died
signal hp_changed(hp: int, hp_max: int)
signal slam_impacted(world_pos: Vector3)

## Stage 1 is an elite gatekeeper skirmish, not an Act Boss: no boss
## HP bar (Act Bosses at the end of Stage 4 set this to true). Its
## state reads diegetically — wound darkening + violet wound sparks.
@export var show_boss_bar: bool = false

var _spark_t: float = 0.0
var _cycle: int = 0
## Phase 2 (Phase B): below cfg.warden_phase2_hp_fraction HP the
## Warden enrages — faster cycle, Sweep chains into Whirlwind,
## and the Slam rings a second time. Still no boss bar.
var phase2: bool = false
var _slam2_left: float = -1.0

func _init() -> void:
	hp_max = 95
	move_speed = 1.4
	attack_range = 2.6
	aggro_range = 16.0
	spirit_value = 25
	gold_value = 100
	telegraph_time = 0.8
	attack_variant = 1  # bare on_strike() calls (tests) slam

## Three telegraphed patterns on a fixed cycle: 0 wide Sweep (parry
## it), 1 heavy Slam + shockwave (plunge the recovery), 2 Whirlwind
## (roll out or boomerang-punish).
func pick_attack() -> int:
	var v: int = _cycle
	_cycle = (_cycle + 1) % 3
	return v

func telegraph_scale(v: int) -> float:
	return [0.6, 1.0, 0.8][v]

## The Sweep is the parryable one (amber-gold); the Slam and the
## Whirlwind are heavy AoE and flash crimson (Phase B telegraphs).
func telegraph_color() -> Color:
	return tuning_cfg().telegraph_parryable_color if attack_variant == 0 \
		else tuning_cfg().telegraph_heavy_color

func attack_clip(v: int) -> String:
	return ["1H_Melee_Attack_Slice_Horizontal", "2H_Melee_Attack_Chop",
			"2H_Melee_Attack_Spin"][v]

func death_clip() -> String:
	return "Death_C_Skeletons"

func _physics_process(delta: float) -> void:
	super(delta)
	if dead:
		return
	# Phase 2 Slam echo: the second shockwave ring lands
	# cfg.warden_phase2_slam_delay after the first.
	if _slam2_left >= 0.0:
		_slam2_left -= delta
		if _slam2_left < 0.0:
			_spawn_slam_ring()
	if hp > hp_max * 0.5:
		return
	_spark_t -= delta
	if _spark_t <= 0.0:
		_spark_t = 0.4
		get_tree().call_group("combat_vfx", "spawn_wound_sparks", global_position)

## The Warden opts OUT of the strike-phase cycle: its wrapper
## process, chained Phase 2 windups and instant slam resolution
## predate the cycle, and its stagger windows (0.4 / 0.8 / 2.0 s)
## already ARE its recovery — the generic back-off must not
## shorten or replace them. It still always fires at windup
## end (the old strike_gate_radius firing gate is retired):
## a fled player gets a whiffed sweep, a ringing slam, a
## spinning whirlwind — never a silently cancelled attack.
func uses_cycle() -> bool:
	return false

## Ground sector shapes for the Warden's three tells: the
## Sweep shows its frontal cone; the Slam and the Whirlwind
## are radial, so they show discs (the whirlwind at its full
## 3.4 m hit/draw radius).
func sector_is_disc(v: int) -> bool:
	return v != 0

func strike_sector_radius(v: int) -> float:
	return 3.4 if v == 2 else attack_range + 0.2

func _spawn_slam_ring() -> void:
	slam_impacted.emit(global_position)
	var ring = ShockwaveScene.instantiate()
	get_parent().add_child(ring)
	ring.global_position = global_position
	ring.source_pos = global_position

func on_strike(_dist: float) -> void:
	match attack_variant:
		0:
			# Wide Sweep: a direct lunge hit, short recovery.
			super.on_strike(_dist)
			if phase2:
				# Phase 2 chain: the Sweep flows straight into a
				# Whirlwind windup (the director token is kept —
				# EnemyBase only releases when no windup follows).
				attack_variant = 2
				windup = 0.0
				cur_telegraph = telegraph_time * telegraph_scale(2)
				attack_started.emit(2)
			else:
				stagger = 0.4
		2:
			# Whirlwind Cleave: a true 360° spin AoE — the one
			# strike exempt from the frontal cone.
			struck.emit(3.4, true)
			if player != null and is_instance_valid(player) \
					and global_position.distance_to(player.global_position) <= 3.4:
				player.take_damage(1, global_position)
			stagger = 0.8
		_:
			_spawn_slam_ring()
			if phase2:
				_slam2_left = tuning_cfg().warden_phase2_slam_delay
			stagger = 2.0  # exposed recovery window after the slam

func take_hit(damage: int, attacker_pos: Vector3, opts: Dictionary = {}) -> bool:
	# Guarded neutral: frontal LIGHT swings CLANG off the bell-guard
	# for no damage. Heavy finishers, plunges, back-strikes, and any
	# hit while he is attacking or recovering land normally.
	if not dead and damage > 0 and stagger <= 0.0 and windup < 0.0 \
			and not bool(opts.get("heavy", false)) and not bool(opts.get("plunge", false)):
		var to_attacker: Vector3 = attacker_pos - global_position
		to_attacker.y = 0.0
		var fwd: Vector3 = -global_transform.basis.z
		fwd.y = 0.0
		if to_attacker.length() > 0.01 and fwd.normalized().dot(to_attacker.normalized()) > 0.3:
			hit_blocked.emit(attacker_pos + Vector3(0, 0.8, 0), false)
			if bool(opts.get("melee", false)) and player != null \
					and is_instance_valid(player) and player is CharacterBody3D:
				var away: Vector3 = player.global_position - global_position
				away.y = 0.0
				if away.length() > 0.01:
					(player as CharacterBody3D).velocity += away.normalized() * 2.2
			return false
	var dmg: int = damage
	if stagger > 0.3:
		dmg = damage * 2
	var was_dead: bool = dead
	var result: bool = super.take_hit(dmg, attacker_pos, opts)
	hp_changed.emit(maxi(hp, 0), hp_max)
	if not was_dead and dead:
		boss_died.emit()
	elif not phase2 and hp <= int(float(hp_max) * tuning_cfg().warden_phase2_hp_fraction):
		# Phase 2 begins: the cycle tightens by the tuning mult.
		phase2 = true
		attack_cooldown *= tuning_cfg().warden_phase2_cooldown_mult
	return result
