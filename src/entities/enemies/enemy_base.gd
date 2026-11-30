class_name EnemyBase
## (launch magnitudes live in TuningConfig: heavy_knockback_*)
extends CharacterBody3D

## Cached once, loaded lazily at runtime - take_hit used to
## load() this from disk on the hot path (Phase A). It MUST
## stay a runtime load, not a const preload: a preload of the
## .tres here poisons any script that statically references a
## class in the enemy chain (run_stage1's AmbushLockdown broke
## its own TuningConfig annotation and the suite hung at line
## 59 - Godot 4.3 compile-order quirk, reproduced 2026-12-01).
static var _tuning_cache: TuningConfig = null
static func tuning_cfg() -> TuningConfig:
	if _tuning_cache == null:
		_tuning_cache = load("res://config/tuning.tres")
	return _tuning_cache
## Greybox enemy brain: idle -> chase -> telegraphed strike. Subclasses set
## stats. take_hit() is the single damage entry point (fail-closed: dead
## enemies and non-positive damage do nothing).

signal died(enemy)
## Fired once, the first time the enemy spots the player (the
## same moment enemy_anim plays the Taunt): audio barks ride it.
signal aggroed
## Emitted on every landed hit; low_hp is the diegetic wound tell
## (true at <= 50% HP) — regular mobs never get floating HP bars.
signal damaged(low_hp: bool)
## A windup began; enemy_anim.gd plays attack_clip(variant).
signal attack_started(variant: int)
## A frontal hit was deflected (shield / guard / hover): clang
## sparks + metallic ping subscribe; no HP was lost.
signal hit_blocked(world_pos: Vector3, broke: bool)
## Fired the moment a melee strike lands its swing (hit or whiff):
## VFX draws the crimson reach arc. is_spin = a true 360° AoE.
signal struck(arc_radius: float, is_spin: bool)

var hp_max: int = 30
var hp: int = 30
var move_speed: float = 2.3
var attack_range: float = 1.7
var aggro_range: float = 9.0
var spirit_value: int = 2
var gold_value: int = 5
var telegraph_time: float = 0.5

var player: Node3D = null
var attack_variant: int = 0
var cur_telegraph: float = 0.5
var _anim_driver: Node = null
var _telegraph_meshes: Array = []
var _telegraph_on: bool = false
var cooldown: float = 0.0
var windup: float = -1.0
var stagger: float = 0.0
## Dual-sided hitstop (Phase B): when the player lands a hit, the
## struck enemy freezes for the same duration the player does —
## brain, windup and animation all pause, then resume.
var hitstop_left: float = 0.0
var _hitstop_ap_speed: float = -1.0
var launched_timer: float = 0.0
var corpse_flight: bool = false
var _domino_hit: Array = []
var dead: bool = false

var _flash_left: float = 0.0
var _anim_player: AnimationPlayer = null
var _wounded: bool = false
var attack_cooldown: float = 1.1
var _base_albedos: Dictionary = {}

func _ready() -> void:
	add_to_group("enemies")
	# Telegraph setup: duplicate materials per instance so one enemy's
	# windup tint never leaks onto its siblings.
	for mi in find_children("*", "MeshInstance3D", true, false):
		if mi.material_override != null:
			mi.material_override = mi.material_override.duplicate()
			_telegraph_meshes.append(mi)
	for mi in _telegraph_meshes:
		if mi.material_override:
			_base_albedos[mi] = mi.material_override.albedo_color
	hp = hp_max
	var ps: Array = get_tree().get_nodes_in_group("player")
	if ps.size() > 0:
		player = ps[0]
	add_child(BlobShadow.new())  # PS2 blob shadow grounds every enemy
	# KayKit-rigged visuals expose an AnimationPlayer under Visual/;
	# primitive greybox visuals have none and skip locomotion playback.
	_anim_player = get_node_or_null("Visual/AnimationPlayer") as AnimationPlayer
	cur_telegraph = telegraph_time
	if _anim_player != null:
		_anim_driver = EnemyAnim.new()
		add_child(_anim_driver)

func _exit_tree() -> void:
	# Never leak a director token into the next scene.
	CombatDirector.shared().release(self)

## Dual-sided hitstop entry (called by PlayerCombat with the exact
## duration the player just froze for). Corpses never freeze.
func apply_hitstop(seconds: float) -> void:
	if dead:
		return
	hitstop_left = maxf(hitstop_left, seconds)

func _physics_process(delta: float) -> void:
	if launched_timer > 0.0 and not dead:
		launched_timer -= delta
		_domino_scan()
	if _flash_left > 0.0:
		_flash_left -= delta
		if _flash_left <= 0.0:
			for mi in _telegraph_meshes:
				if mi.material_override and _base_albedos.has(mi):
					mi.material_override.albedo_color = _base_albedos[mi]
	if hitstop_left > 0.0 and not dead:
		# Frozen solid: no gravity, no brain, no windup progress.
		# (Driverless rigs pause their AnimationPlayer here; the
		# EnemyAnim driver handles its own pause/resume.)
		hitstop_left -= delta
		if _anim_player != null and _anim_driver == null:
			if _hitstop_ap_speed < 0.0:
				_hitstop_ap_speed = _anim_player.speed_scale
			_anim_player.speed_scale = 0.0
			if hitstop_left <= 0.0:
				_anim_player.speed_scale = _hitstop_ap_speed
				_hitstop_ap_speed = -1.0
		return
	if dead:
		if corpse_flight:
			# A heavy killing blow launched this corpse: it arcs,
			# lands and settles while the death clip plays; the
			# 0.65 s death timer still frees it.
			velocity.y -= 22.0 * delta
			velocity.x = move_toward(velocity.x, 0.0, 16.0 * delta)
			velocity.z = move_toward(velocity.z, 0.0, 16.0 * delta)
			move_and_slide()
		return
	_update_locomotion()
	velocity.y -= 22.0 * delta
	if stagger > 0.0:
		stagger -= delta
		move_and_slide()
		return
	if player == null or not is_instance_valid(player):
		move_and_slide()
		return
	var to_p: Vector3 = player.global_position - global_position
	to_p.y = 0.0
	var dist: float = to_p.length()
	cooldown -= delta
	if windup >= 0.0:
		windup += delta
		velocity.x = 0.0
		velocity.z = 0.0
		_apply_telegraph(clampf(windup / cur_telegraph, 0.0, 1.0))
		if windup >= cur_telegraph:
			windup = -1.0
			_clear_telegraph()
			cooldown = attack_cooldown
			if dist <= strike_gate_radius():
				on_strike(dist)
			# The attack token frees when the strike resolves —
			# unless on_strike chained straight into a new windup
			# (Warden Phase 2 Sweep -> Whirlwind keeps its seat).
			if windup < 0.0:
				CombatDirector.shared().release(self)
		move_and_slide()
		return
	var cfg_d: TuningConfig = tuning_cfg()
	var holds_token: bool = CombatDirector.shared().holds(self)
	if dist <= aggro_range and dist > attack_range:
		# Attack director: tokenless enemies stop at the flank
		# ring (attack_range + director_flank_distance) and circle
		# there instead of crowding into the player's face.
		var stop: float = attack_range if holds_token \
			else attack_range + cfg_d.director_flank_distance
		if dist > stop:
			var dir: Vector3 = to_p.normalized()
			if dist < aggro_range * 0.8:
				# Deterministic flank bias: packs spread instead of stacking.
				var side: float = 1.0 if get_instance_id() % 2 == 0 else -1.0
				dir = (dir + Vector3(-dir.z, 0, dir.x) * side * 0.35).normalized()
			var push: Vector3 = _separation_push()
			if push.length() > 0.01:
				dir = (dir + push * 1.4).normalized()
			velocity.x = dir.x * move_speed
			velocity.z = dir.z * move_speed
			_face(dir)
		else:
			_circle_player(to_p, dist)
	elif dist <= attack_range and cooldown <= 0.0:
		if holds_token or CombatDirector.shared().try_acquire(self, cfg_d):
			windup = 0.0
			attack_variant = pick_attack()
			cur_telegraph = telegraph_time * telegraph_scale(attack_variant)
			attack_started.emit(attack_variant)
			_face(to_p.normalized())
		else:
			_circle_player(to_p, dist)
	else:
		# Even at rest, packmates shuffle apart instead of
		# standing stacked inside each other.
		var rest_push: Vector3 = _separation_push()
		if rest_push.length() > 0.05:
			velocity.x = rest_push.x * move_speed * 0.6
			velocity.z = rest_push.z * move_speed * 0.6
		else:
			velocity.x = 0.0
			velocity.z = 0.0
	move_and_slide()

## Attack-director holding pattern: circle the player at the
## flank ring, drifting tangentially (deterministic side per
## instance) with a soft radial spring onto the ring itself.
func _circle_player(to_p: Vector3, dist: float) -> void:
	var hold: float = attack_range + tuning_cfg().director_flank_distance
	var inward: Vector3 = to_p.normalized()
	var side: float = 1.0 if get_instance_id() % 2 == 0 else -1.0
	var tangent := Vector3(-inward.z, 0, inward.x) * side
	var radial: Vector3 = inward * clampf((dist - hold) * 1.5, -1.0, 1.0)
	var dir: Vector3 = (tangent * 0.8 + radial).normalized()
	var push: Vector3 = _separation_push()
	if push.length() > 0.01:
		dir = (dir + push * 1.4).normalized()
	velocity.x = dir.x * move_speed * 0.7
	velocity.z = dir.z * move_speed * 0.7
	_face(inward)

## Boids-lite separation: packmates inside ~1.15 m push apart,
## so a hunting pack rings the player instead of stacking into
## one camera-blocking column of bones on the same spot.
func _separation_push() -> Vector3:
	var push := Vector3.ZERO
	for o in get_tree().get_nodes_in_group("enemies"):
		if o == self or not is_instance_valid(o):
			continue
		var away: Vector3 = global_position - (o as Node3D).global_position
		away.y = 0.0
		var d: float = away.length()
		if d > 0.01 and d < 1.15:
			push += away / d * (1.15 - d)
	return push

## Attack-pattern hooks: enemy_anim.gd plays the clips; subclasses
## override the tables. The variant is picked when a windup starts.
## How close the player must be at windup end for the strike to
## fire at all. Default: a half-step beyond attack_range. Wide
## AoE strikes (the Warden's whirlwind) override so their gate
## reaches their full drawn radius — no silent 3.1 m cap on a
## ring drawn at 3.4 m.
func strike_gate_radius() -> float: return attack_range + 0.5
func pick_attack() -> int: return 0
func telegraph_scale(_v: int) -> float: return 1.0
func attack_clip(_v: int) -> String: return "1H_Melee_Attack_Chop"
func death_clip() -> String: return "Death_A"
func block_advance() -> bool: return false
func has_taunt() -> bool: return false

## Rigged visuals play their walk cycle while moving, idle otherwise.
## (When an EnemyAnim driver exists it owns all clip selection.)
func _update_locomotion() -> void:
	if _anim_player == null or _anim_driver != null:
		return
	var target: String = "Walking_A" if Vector2(velocity.x, velocity.z).length() > 0.6 else "Idle"
	if _anim_player.has_animation(target) and (_anim_player.current_animation != target or not _anim_player.is_playing()):
		_anim_player.play(target)

## External stagger (Timed Shield Parry): sets the stagger window and
## cancels any windup, without touching HP.
func apply_stagger(seconds: float) -> void:
	if dead:
		return
	stagger = maxf(stagger, seconds)
	if windup >= 0.0:
		CombatDirector.shared().release(self)
	windup = -1.0
	_clear_telegraph()

## Hit-flash: meshes go bright white for 0.08 s (albedo only, so the
## windup telegraph's emission channel is untouched).
func _flash() -> void:
	_flash_left = 0.08
	for mi in _telegraph_meshes:
		if mi.material_override:
			mi.material_override.albedo_color = Color(1, 1, 1)

## Diegetic wound: at <= 50% HP the albedo the hit-flash restores to is
## darkened and any decorative mesh drops — the body tells the damage.
func _apply_wound() -> void:
	for mi in _telegraph_meshes:
		if mi.material_override and _base_albedos.has(mi):
			_base_albedos[mi] = _base_albedos[mi] * Color(0.55, 0.5, 0.5)
			if _flash_left <= 0.0:
				mi.material_override.albedo_color = _base_albedos[mi]
	var decor: Node = get_node_or_null("Decor")
	if decor:
		decor.hide()

## Strike hook: default is a direct hit; the Warden overrides with a slam.
## The forward lunge means backpedaling alone no longer dodges a swing.
## Honest frontal cone: a strike only connects inside
## attack_range + 0.2 AND a ~75° frontal cone (dot >= 0.25), so
## dodging behind a winding-up enemy cleanly avoids the swing.
## Measured fresh at the strike moment — the player may have
## moved since the windup began.
func _strike_lands() -> bool:
	if player == null or not is_instance_valid(player):
		return false
	var to_p: Vector3 = player.global_position - global_position
	to_p.y = 0.0
	if to_p.length() > attack_range + 0.2:
		return false
	var fwd: Vector3 = -global_transform.basis.z
	fwd.y = 0.0
	if fwd.length() < 0.01 or to_p.length() < 0.01:
		return false
	return fwd.normalized().dot(to_p.normalized()) >= 0.25

func on_strike(_dist: float) -> void:
	struck.emit(attack_range + 0.2, false)
	var fwd: Vector3 = -global_transform.basis.z
	fwd.y = 0.0
	if fwd.length() > 0.01:
		velocity += fwd.normalized() * 4.5
	if _strike_lands():
		player.take_damage(1, global_position)

## Telegraph glint color for the CURRENT attack (Phase B): the
## player reads parryable vs heavy/unblockable off the color.
## Base melee is parryable (warm amber-gold); the Warden
## overrides for its AoE patterns (crimson).
func telegraph_color() -> Color:
	return tuning_cfg().telegraph_parryable_color

## Telegraph: a crisp weapon/eye glint ramps while winding up.
## No body scale swell — the rubber-balloon pulse lied about the
## enemy's real silhouette (and stomped authored instance
## scales like the Warden's 1.45x).
func _apply_telegraph(progress: float) -> void:
	_telegraph_on = true
	for mi in _telegraph_meshes:
		var m: StandardMaterial3D = mi.material_override
		if m:
			m.emission_enabled = true
			m.emission = telegraph_color()
			m.emission_energy_multiplier = 0.4 + 1.2 * progress

func _clear_telegraph() -> void:
	if not _telegraph_on:
		return
	_telegraph_on = false
	for mi in _telegraph_meshes:
		var m: StandardMaterial3D = mi.material_override
		if m:
			m.emission_enabled = false

func _face(dir: Vector3) -> void:
	if dir.length() > 0.01:
		rotation.y = atan2(-dir.x, -dir.z)

## Domino knockback: a launched body is itself a weapon for 0.45 s —
## enemies it touches take 10 + stagger, breakables take a heavy 20,
## each at most once per launch.
func _domino_scan() -> void:
	for e in get_tree().get_nodes_in_group("enemies"):
		if e == self or e.dead or e in _domino_hit:
			continue
		if global_position.distance_to(e.global_position) <= 1.2:
			_domino_hit.append(e)
			if e.take_hit(10, global_position, {}) and player:
				PlayerCombat.reward_kill(player, e)
	for b in get_tree().get_nodes_in_group("breakable"):
		if b in _domino_hit:
			continue
		if global_position.distance_to(b.global_position) <= 1.2:
			_domino_hit.append(b)
			b.take_hit(20, global_position, {"heavy": true})

func take_hit(damage: int, attacker_pos: Vector3, opts: Dictionary = {}) -> bool:
	if dead or damage <= 0:
		return false
	hp -= damage
	_flash()
	var low_hp: bool = hp <= int(hp_max * 0.5)
	if low_hp and not _wounded:
		_wounded = true
		_apply_wound()
	damaged.emit(low_hp)
	if hp <= 0:
		dead = true
		CombatDirector.shared().release(self)
		died.emit(self)
		if _anim_player != null:
			# Animated death: the rig plays its collapse clip while
			# the corpse lies inert; freed once the clip has landed.
			remove_from_group("enemies")
			collision_layer = 0
			# Killing-blow launch: a heavy finisher sends the
			# corpse flying before it settles (mask kept, so it
			# lands on the world instead of sinking through it;
			# physics stays on for the flight).
			var away_c: Vector3 = global_position - attacker_pos
			away_c.y = 0.0
			if bool(opts.get("heavy", false)) and not has_signal("boss_died") \
					and away_c.length() > 0.01:
				velocity = away_c.normalized() * tuning_cfg().heavy_knockback_horizontal \
					+ Vector3(0, tuning_cfg().heavy_knockback_upward, 0)
				corpse_flight = true
			else:
				collision_mask = 0
				set_physics_process(false)
			if _anim_driver != null:
				_anim_driver.play_death()
			get_tree().create_timer(0.65).timeout.connect(queue_free)
		else:
			queue_free()
		return true
	# Committed-swing poise: past 45% of the windup, only heavy or plunge
	# hits interrupt — a light hit lands (damage + flash) but the swing
	# still comes out. Early windup stays interruptible, so spacing and
	# reactions still feel fair. Applies uniformly, Warden included.
	var committed: bool = windup >= cur_telegraph * 0.45
	if committed and not bool(opts.get("heavy", false)) and not bool(opts.get("plunge", false)):
		return false
	# Never shorten an existing longer window (Warden slam recovery = 2.0s).
	stagger = maxf(stagger, 0.25)
	if windup >= 0.0:
		CombatDirector.shared().release(self)
	windup = -1.0
	_clear_telegraph()
	var away: Vector3 = global_position - attacker_pos
	away.y = 0.0
	if away.length() > 0.01:
		if bool(opts.get("heavy", false)) and not has_signal("boss_died"):
			# Heavy launch: non-boss enemies leave the ground — knock
			# them off ledges and into hazards.
			velocity = away.normalized() * tuning_cfg().heavy_knockback_horizontal + Vector3(0, tuning_cfg().heavy_knockback_upward, 0)
			launched_timer = 0.45
			_domino_hit.clear()
		else:
			velocity += away.normalized() * 3.0
	return false
