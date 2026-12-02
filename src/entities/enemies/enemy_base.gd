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
## Maximo attack cycle (windup -> strike phase -> recovery):
## strike_left ticks the committed strike phase (the lunge runs
## and the cone re-tests every frame; _strike_live stays true
## until the phase ends or a parry cancels it), recover_left
## ticks the back-off window that follows. The director token
## is held across both and freed when recovery ends.
var strike_left: float = -1.0
var recover_left: float = -1.0
var _strike_live: bool = false
var _strike_dir: Vector3 = Vector3.ZERO
var _strike_hit_done: bool = false
## Windup ground sector: the strike's true shape drawn on the
## floor while winding up (radius/cone from the cycle hooks).
## Presentation only — never in _telegraph_meshes, so neither
## the glint ramp nor the hit-flash can tint it.
var _sector: MeshInstance3D = null
var _sector_mat: StandardMaterial3D = null
## Dual-sided hitstop (Phase B): when the player lands a hit, the
## struck enemy freezes for the same duration the player does —
## brain, windup and animation all pause, then resume.
var hitstop_left: float = 0.0
var _hitstop_ap_speed: float = -1.0
var launched_timer: float = 0.0
## Distance-sleep anchor: the position after the last frame
## this enemy actually simulated (steering tail ran). A far,
## grounded enemy whose transform still matches the anchor
## skips move_and_slide; any external move (teleport, launch
## landing elsewhere) mismatches and buys one simulated frame
## so the physics server registers the new transform — area
## overlaps (acid pools, ambush triggers) depend on it.
var _sleep_anchor: Vector3 = Vector3.ZERO
var _sleep_anchor_set: bool = false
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
	_build_sector_node()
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
	# Distance sleep (perf, 2026-12-02): a grounded enemy at
	# rest far beyond its aggro band has nothing to simulate —
	# skip steering, separation and move_and_slide until the
	# player closes in. Combat states never sleep: stagger and
	# hitstop returned above, and windup / strike / recovery
	# are excluded here (a launched enemy is airborne, so the
	# floor test excludes it too). The anchor guard keeps the
	# sleep honest: if anything moved this body since its last
	# simulated frame (a teleport, a scripted placement), fall
	# through and simulate once — without that move_and_slide
	# the physics server never registers the new transform
	# and area overlaps (acid, triggers) silently never fire.
	if is_on_floor() and windup < 0.0 and not _strike_live \
			and recover_left < 0.0 \
			and dist > maxf(aggro_range * 2.4, 34.0) \
			and _sleep_anchor_set \
			and global_position.distance_squared_to(_sleep_anchor) < 0.000001:
		velocity = Vector3.ZERO
		return
	if _strike_live:
		# Strike phase: the committed lunge runs and the cone
		# re-tests every frame (see _process_strike).
		_process_strike(delta)
		move_and_slide()
		return
	if recover_left >= 0.0:
		# Recovery: back off toward the flank ring, token still
		# held — it frees only when this window ends.
		_process_recovery(delta, to_p, dist)
		move_and_slide()
		return
	if windup >= 0.0:
		windup += delta
		velocity.x = 0.0
		velocity.z = 0.0
		var prog: float = clampf(windup / cur_telegraph, 0.0, 1.0)
		_apply_telegraph(prog)
		_sector_update(prog)
		if windup >= cur_telegraph:
			windup = -1.0
			_clear_telegraph()
			cooldown = attack_cooldown
			if uses_cycle():
				# The strike ALWAYS fires now (whiffs included):
				# the old strike_gate_radius firing gate is gone.
				_begin_strike()
			else:
				# Opt-out patterns (the Warden) resolve instantly
				# as before — but also always fire.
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
		# there instead of crowding into the player's face. An
		# enemy whose cooldown is ready presses to attack_range
		# even without a token — that press-in is what lets a
		# recovered attacker re-approach and take the next token
		# instead of circling the ring forever.
		var stop: float = attack_range if (holds_token or cooldown <= 0.0) \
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
			# Approach softening: the last stretch is walked,
			# not sprinted, and the turn is rate-capped.
			var spd: float = move_speed
			if dist < aggro_range * cfg_d.approach_slow_radius_mult:
				spd *= cfg_d.approach_slow_mult
			velocity.x = dir.x * spd
			velocity.z = dir.z * spd
			_face_capped(dir, delta)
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
			# Tokenless but already in the player's face: HOLD and
			# face them, ready to take the next freed token — never
			# spring back out to the flank ring. The ring retreat
			# read as the enemy "avoiding" the player at point
			# blank (Kazuo, 2026-12-01): unhittable, never
			# attacking. Circling stays for the mid band only.
			velocity.x = 0.0
			velocity.z = 0.0
			_face(to_p.normalized())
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
	_sleep_anchor = global_position
	_sleep_anchor_set = true

## Attack-director holding pattern: circle the player at the
## flank ring, drifting tangentially (deterministic side per
## instance) with a soft radial spring onto the ring itself.
func _circle_player(to_p: Vector3, dist: float) -> void:
	EnemySteering.circle_player(self, to_p, dist)

## Boids-lite separation: packmates inside ~1.15 m push apart,
## so a hunting pack rings the player instead of stacking into
## one camera-blocking column of bones on the same spot.
func _separation_push() -> Vector3:
	return EnemySteering.separation_push(self)

## Attack-pattern hooks: enemy_anim.gd plays the clips; subclasses
## override the tables. The variant is picked when a windup starts.
func pick_attack() -> int: return 0
func telegraph_scale(_v: int) -> float: return 1.0
func attack_clip(_v: int) -> String: return "1H_Melee_Attack_Chop"
func death_clip() -> String: return "Death_A"
func block_advance() -> bool: return false
func has_taunt() -> bool: return false

## --- Maximo attack-cycle hooks ---------------------------------
## uses_cycle(): false opts out of the phase machine and keeps
## the instant on_strike resolution (the Warden — its wrapper
## process and chained windups predate the cycle). Opt-outs
## still always fire at windup end: the old strike_gate_radius
## firing gate is retired for everyone.
func uses_cycle() -> bool: return true
## How long the committed strike phase lasts (variant-indexed).
func strike_duration(_v: int) -> float: return tuning_cfg().enemy_strike_duration
## Lunge speed at strike start, decaying linearly to 0 across
## the phase along the facing committed at windup end.
func strike_lunge_speed(_v: int) -> float: return tuning_cfg().enemy_strike_lunge_speed
## Vertical hop velocity at strike start (leap attacks); 0 = grounded.
func strike_hop(_v: int) -> float: return 0.0
## Back-off window after the strike phase; the director token
## is released when it ends, not when the strike resolves.
func recover_time(_v: int) -> float: return tuning_cfg().enemy_recover_time
## Radius carried by the struck signal (the reach-arc VFX draws
## exactly this) and the strike's base hit-test radius.
func strike_radius(_v: int) -> float: return attack_range + 0.2
## True for 360° strikes: struck reports a spin and the windup
## sector draws a full disc instead of a frontal fan.
func strike_is_spin(_v: int) -> bool: return false
## Damage kind passed to the player ("" = a normal, parryable
## hit; the Captain's slam passes "unblockable").
func strike_damage_kind(_v: int) -> String: return ""
## Frontal-cone dot threshold the strike tests with — the
## ground sector's half-angle is acos(this), so cue and hit
## test can never disagree.
func strike_cone_dot(_v: int) -> float: return 0.25
## Windup sector shape: a full disc for spin/AoE strikes.
func sector_is_disc(v: int) -> bool: return strike_is_spin(v)
## Windup sector radius: the hit radius PLUS the distance the
## lunge can still carry the strike during its phase.
func strike_sector_radius(v: int) -> float:
	return strike_radius(v) + strike_lunge_speed(v) * strike_duration(v)

## Strike phase entry: the swing fires NOW — struck (reach arc
## + whoosh) reads at this exact moment, the lunge direction is
## the facing committed at windup end, and the sector hides.
func _begin_strike() -> void:
	var v: int = attack_variant
	_strike_live = true
	_strike_hit_done = false
	strike_left = strike_duration(v)
	var fwd: Vector3 = -global_transform.basis.z
	fwd.y = 0.0
	_strike_dir = fwd.normalized() if fwd.length() > 0.01 else Vector3(0, 0, -1)
	_sector_hide()
	struck.emit(strike_radius(v), strike_is_spin(v))
	var hop: float = strike_hop(v)
	if hop != 0.0:
		velocity.y = hop

## One strike-phase frame: decaying lunge along the committed
## facing, cone re-tested from the CURRENT position, damage at
## most once. A parry mid-phase cancels into stagger (the
## swing was stopped cold) — _strike_live drops inside
## take_damage and this frame simply stops driving the phase.
func _process_strike(delta: float) -> void:
	strike_left -= delta
	var dur: float = maxf(strike_duration(attack_variant), 0.01)
	var frac: float = clampf(1.0 - strike_left / dur, 0.0, 1.0)
	var spd: float = strike_lunge_speed(attack_variant) * (1.0 - frac)
	velocity.x = _strike_dir.x * spd
	velocity.z = _strike_dir.z * spd
	if not _strike_hit_done and player != null and is_instance_valid(player) \
			and _strike_lands():
		_strike_hit_done = true
		player.take_damage(1, global_position, strike_damage_kind(attack_variant))
		if not _strike_live:
			return  # parried: apply_stagger already moved us on
	if strike_left <= 0.0 and _strike_live:
		_strike_live = false
		strike_left = -1.0
		recover_left = recover_time(attack_variant)
		velocity.x = 0.0
		velocity.z = 0.0

## One recovery frame: back away from the player toward the
## flank ring (attack_range + director_flank_distance) at the
## back-off rate, still facing the player. Reaching the ring
## settles to a hold; separation still applies so a recovering
## pack does not stack. The token frees as the window ends.
func _process_recovery(delta: float, to_p: Vector3, dist: float) -> void:
	recover_left -= delta
	var cfg_r: TuningConfig = tuning_cfg()
	var ring: float = attack_range + cfg_r.director_flank_distance
	var away: Vector3 = -to_p.normalized() if dist > 0.01 else -_strike_dir
	var press: float = clampf((ring - dist) * 1.5, 0.0, 1.0)
	var vel: Vector3 = away * (press * move_speed * cfg_r.enemy_recover_backoff_mult)
	var push: Vector3 = _separation_push()
	if push.length() > 0.01:
		vel += push * move_speed * cfg_r.enemy_recover_backoff_mult * 1.2
	velocity.x = vel.x
	velocity.z = vel.z
	if dist > 0.01:
		_face(to_p.normalized())
	if recover_left <= 0.0:
		recover_left = -1.0
		if windup < 0.0:
			CombatDirector.shared().release(self)

## --- Windup ground sector ---------------------------------------
## Built in _ready (after the telegraph material scan, so it
## never joins _telegraph_meshes) and re-shaped at each windup
## start for the current variant. Counter-scaled against the
## enemy's authored instance scale (the Warden's 1.45x must not
## inflate the cue — the cue is a promise about world meters).
func _build_sector_node() -> void:
	_sector_mat = StandardMaterial3D.new()
	_sector_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_sector_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_sector_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_sector_mat.albedo_color = Color(1, 1, 1, 0)
	_sector = MeshInstance3D.new()
	_sector.name = "StrikeSector"
	_sector.material_override = _sector_mat
	_sector.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_sector.position = Vector3(0, 0.06, 0)
	_sector.visible = false
	var sx: float = scale.x if absf(scale.x) > 0.001 else 1.0
	var sz: float = scale.z if absf(scale.z) > 0.001 else 1.0
	_sector.scale = Vector3(1.0 / sx, 1.0, 1.0 / sz)
	add_child(_sector)

func _sector_update(prog: float) -> void:
	if _sector == null:
		return
	if not _sector.visible:
		_sector_build_mesh()
		_sector.visible = true
	var c: Color = telegraph_color()
	c.a = lerpf(0.10, 0.35, prog)
	_sector_mat.albedo_color = c

func _sector_hide() -> void:
	if _sector != null:
		_sector.visible = false

## Fan (frontal cone, forward = -Z) or full disc, built from
## plain arrays — WebGL2-safe, no ImmediateMesh/SurfaceTool.
func _sector_build_mesh() -> void:
	var v: int = attack_variant
	var radius: float = strike_sector_radius(v)
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var idx := PackedInt32Array()
	verts.append(Vector3.ZERO)
	normals.append(Vector3.UP)
	if sector_is_disc(v):
		var seg: int = 28
		for i in seg + 1:
			var a: float = TAU * float(i) / float(seg)
			verts.append(Vector3(sin(a) * radius, 0, -cos(a) * radius))
			normals.append(Vector3.UP)
		for i in seg:
			idx.append_array([0, i + 2, i + 1])
	else:
		var half: float = acos(clampf(strike_cone_dot(v), -1.0, 1.0))
		var seg: int = 20
		for i in seg + 1:
			var a: float = lerpf(-half, half, float(i) / float(seg))
			verts.append(Vector3(sin(a) * radius, 0, -cos(a) * radius))
			normals.append(Vector3.UP)
		for i in seg:
			idx.append_array([0, i + 2, i + 1])
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_INDEX] = idx
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	_sector.mesh = mesh

## Rigged visuals play their walk cycle while moving, idle otherwise.
## (When an EnemyAnim driver exists it owns all clip selection.)
func _update_locomotion() -> void:
	if _anim_player == null or _anim_driver != null:
		return
	var target: String = "Walking_A" if Vector2(velocity.x, velocity.z).length() > 0.6 else "Idle"
	if _anim_player.has_animation(target) and (_anim_player.current_animation != target or not _anim_player.is_playing()):
		_anim_player.play(target)

## External stagger (Timed Shield Parry): sets the stagger window and
## cancels any windup, without touching HP. A parry also stops a
## live strike phase cold (the swing met the shield) and cancels
## a recovery back-off — any phase cancel frees the token.
func apply_stagger(seconds: float) -> void:
	if dead:
		return
	stagger = maxf(stagger, seconds)
	if windup >= 0.0 or _strike_live or recover_left >= 0.0:
		CombatDirector.shared().release(self)
	if _strike_live:
		# The parried swing stops dead: no leftover lunge slide.
		velocity.x = 0.0
		velocity.z = 0.0
	windup = -1.0
	_strike_live = false
	strike_left = -1.0
	recover_left = -1.0
	_clear_telegraph()

## Hit-flash: meshes go bright white for 0.08 s (albedo only, so the
## windup telegraph's emission channel is untouched).
func _flash() -> void:
	EnemyTelegraph.flash(self)

## Diegetic wound: at <= 50% HP the albedo the hit-flash restores to is
## darkened and any decorative mesh drops — the body tells the damage.
func _apply_wound() -> void:
	EnemyTelegraph.apply_wound(self)

## Instant strike resolution — the OPT-OUT path only (uses_cycle()
## == false, i.e. the Warden): cycle users never call this; their
## strike runs as a phase (see _begin_strike). The Warden
## overrides with its slam/sweep/whirlwind table.
## The forward lunge means backpedaling alone no longer dodges a swing.
## Honest frontal cone: a strike only connects inside
## strike_radius(v) AND the variant's frontal cone (dot >=
## strike_cone_dot(v), ~75° at the 0.25 default), so dodging
## behind a winding-up enemy cleanly avoids the swing.
## Re-measured every frame of the strike phase — the player
## may have moved since the windup began.
func _strike_lands() -> bool:
	if player == null or not is_instance_valid(player):
		return false
	var to_p: Vector3 = player.global_position - global_position
	to_p.y = 0.0
	if to_p.length() > strike_radius(attack_variant):
		return false
	var fwd: Vector3 = -global_transform.basis.z
	fwd.y = 0.0
	if fwd.length() < 0.01 or to_p.length() < 0.01:
		return false
	return fwd.normalized().dot(to_p.normalized()) >= strike_cone_dot(attack_variant)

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
	EnemyTelegraph.apply(self, progress)

func _clear_telegraph() -> void:
	EnemyTelegraph.clear(self)
	_sector_hide()

func _face(dir: Vector3) -> void:
	EnemySteering.face(self, dir)

## Chase-only turn-capped facing (approach softening).
func _face_capped(dir: Vector3, delta: float) -> void:
	EnemySteering.face_capped(self, dir, tuning_cfg().enemy_turn_rate * delta)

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
	# Strike phase: fully committed — damage and flash land, but
	# NOTHING short of death interrupts the swing (not even a
	# heavy or plunge hit: the phase lasts 0.18 s and the hit
	# test is already running). A parry is the one exception,
	# and it arrives via apply_stagger, not here.
	if _strike_live:
		return false
	# Committed-swing poise: past 45% of the windup, only heavy or plunge
	# hits interrupt — a light hit lands (damage + flash) but the swing
	# still comes out. Early windup stays interruptible, so spacing and
	# reactions still feel fair. Applies uniformly, Warden included.
	var committed: bool = windup >= cur_telegraph * 0.45
	if committed and not bool(opts.get("heavy", false)) and not bool(opts.get("plunge", false)):
		return false
	# Never shorten an existing longer window (Warden slam recovery = 2.0s).
	stagger = maxf(stagger, 0.25)
	if windup >= 0.0 or recover_left >= 0.0:
		CombatDirector.shared().release(self)
	windup = -1.0
	recover_left = -1.0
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
