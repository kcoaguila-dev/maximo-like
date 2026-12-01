class_name PlayerController
extends CharacterBody3D
## Thin physics adapter over the pure core. Input lives in player_input.gd,
## hit queries and damage in player_combat.gd, rules in src/core/.
## Tests drive the public do_* methods instead of synthetic Input events.

signal armor_changed(tier: int, hp: int)
signal shield_thrown
signal shield_returned
signal shield_changed(durability: float, broken: bool)
signal spirits_changed(total: int)
signal gold_changed(unbanked: int)
signal died
signal death_begun(dropped_gold: int)
signal respawned
signal lives_changed(lives: int, max_lives: int)
signal game_over
signal life_gained
signal relic_acquired(relic_id: String)
signal storm_arc(from_pos: Vector3, to_pos: Vector3)
signal quake_performed(world_pos: Vector3)
signal checkpoint_set(pos: Vector3)
# Combat feedback (Phase 5): audio/VFX/shake subscribe; gameplay never listens.
signal swing_performed(combo_step: int)
signal hit_landed(world_pos: Vector3, heavy: bool, is_plunge: bool)
signal plunge_bounced(world_pos: Vector3)
signal shield_blocked(world_pos: Vector3, broken: bool)
signal parry_landed(world_pos: Vector3)
signal spin_slash_performed(world_pos: Vector3)
## Presentation-only (Phase D): a melee hit connected while the
## Flameblade is owned, so VFX can flash amber without reading
## relic state. Gameplay never listens to this.
signal flame_hit_landed(world_pos: Vector3)
signal mantle_landed(world_pos: Vector3)
# Soul Weapon (Part 1): draw lifecycle + arsenal changes.
# Audio/VFX/HUD subscribe; gameplay never listens.
signal soul_draw_started
signal soul_weapon_drawn
signal soul_weapon_sheathed
signal arsenal_changed(equipped_id: String)
# Belfry key (Part 2): the GateKey pickup claims it; HUD and
# audio subscribe for the banner + chime.
signal gate_key_acquired

const LocomotionStateScript := preload("res://src/entities/player/states/locomotion_state.gd")
const AerialStateScript := preload("res://src/entities/player/states/aerial_state.gd")
const MeleeStateScript := preload("res://src/entities/player/states/melee_combo_state.gd")
const HeavyChopStateScript := preload("res://src/entities/player/states/heavy_chop_state.gd")
const PlungeStateScript := preload("res://src/entities/player/states/plunge_state.gd")
const MantleStateScript := preload("res://src/entities/player/states/mantle_state.gd")
const GuardStateScript := preload("res://src/entities/player/states/shield_guard_state.gd")
const DrawSoulWeaponStateScript := preload("res://src/entities/player/states/draw_soul_weapon_state.gd")
const SoulSwingStateScript := preload("res://src/entities/player/states/soul_swing_state.gd")
const DodgeStateScript := preload("res://src/entities/player/states/dodge_state.gd")
const HurtStateScript := preload("res://src/entities/player/states/hurt_grim_state.gd")
const DeadStateScript := preload("res://src/entities/player/states/dead_state.gd")

var cfg: TuningConfig
var armor: ArmorState
var fsm: StateMachine
var input_handler: PlayerInput = PlayerInput.new()

var move_input: Vector2 = Vector2.ZERO
var guard_held: bool = false
var attack_buffered: bool = false
var heavy_buffered: bool = false
## Action buffers age out (cfg.action_buffer_seconds) exactly like
## the jump buffer: a press is a short-lived intent, never a
## haunted trigger that fires half a second later on landing.
var attack_buffer_age: float = -1.0
var heavy_buffer_age: float = -1.0
var dodge_buffer_age: float = -1.0
var plunge_requested: bool = false
var jumps_used: int = 0
var time_since_grounded: float = 99.0
var jump_buffer_age: float = -1.0
var shield_durability: float = 0.0
var shield_broken: bool = false
## Physical shield state: while the boomerang is out, the shield
## is NOT on the knight's arm - no guard, no blocking, no mesh.
var shield_in_flight: bool = false
## Live ShieldBoomerang count: shield_in_flight holds until the
## last disc comes home.
var shield_discs_out: int = 0
## Life counter, bumped on every respawn: a disc thrown by a
## previous life captures the generation at throw time, so its
## tree_exited callback can tell it is stale and must not touch
## the new life's disc bookkeeping.
var life_generation: int = 0
var shield_time_since_hit: float = 99.0
var pogo_chain: int = 0
var spirits: int = 0
var unbanked_gold: int = 0
var banked_gold: int = 0
var checkpoint_position: Vector3
var last_safe_ground_pos: Vector3
## Highest point of the current airborne stretch (lethal-fall rule).
var fall_peak_y: float = 0.0
var hitstop_left: float = 0.0
var guard_age: float = 0.0
var dodge_buffered: bool = false
var dodge_cooldown_left: float = 0.0
var air_slash_used: bool = false
var hurt_left: float = 0.0
var invuln_left: float = 0.0
## Post-hit i-frames only (set by PlayerDamage when a hit lands,
## and at respawn). invuln_left is the shared pool — dodge rolls
## also raise it — but ground shockwaves consult this timer
## alone: a roll must not substitute for jumping the ring.
var hurt_invuln_left: float = 0.0
var combo_step: int = 0
var combo_idle_time: float = 0.0
## Mantle arc endpoints, captured by try_mantle() for MantleState.
var mantle_from: Vector3 = Vector3.ZERO
var mantle_to: Vector3 = Vector3.ZERO
var input_locked_for_test: bool = false
## Test hook: run die()'s dramatic DeadState path even in
## headless suites (which otherwise take the instant respawn),
## so the void soft-lock regression can exercise the real beat.
var dramatic_death_for_test: bool = false
var relics: RelicState = null
## Soul Weapon (Part 1): cross-stage arsenal + drawn stance.
## Spirits (above) are the charge pool that fuels it.
var arsenal: ArsenalState = null
var soul_weapon_active: bool = false
## Belfry key (Part 2): held from the Captain's GateKey drop
## until the stage reloads; respawns never take it away.
var has_gate_key: bool = false
var lives: int = 3
## >= 0 while the dramatic death sequence is running (re-entry
## guard for the void net / hazard basins, which call die() every
## frame); -1 during normal play.
var death_seq: float = -1.0
var game_over_active: bool = false

@onready var rig: CameraRig = $CameraRig
@onready var body_pivot: Node3D = $BodyPivot

func _ready() -> void:
	cfg = load("res://config/tuning.tres")
	armor = ArmorState.new(ArmorState.Tier.SILVER)
	relics = RelicState.new()
	arsenal = ArsenalState.new()
	arsenal.load_game()
	arsenal.arsenal_changed.connect(func(id: String) -> void: arsenal_changed.emit(id))
	lives = cfg.starting_lives
	relics.relic_acquired.connect(func(id: String) -> void: relic_acquired.emit(id))
	shield_durability = cfg.shield_max_durability
	checkpoint_position = global_position
	last_safe_ground_pos = global_position
	fall_peak_y = global_position.y
	add_to_group("player")
	# Ember glow: the knight's core casts a soft warm light, so
	# dark interiors (the catacombs above all) stay readable -
	# whatever you are fighting is never in pitch black. Kazuo,
	# 2026-11-30 23:27: the catacombs' design made it hard to
	# see what was going on.
	var ember := OmniLight3D.new()
	ember.name = "EmberLight"
	ember.light_color = Color(1.0, 0.72, 0.42)
	ember.light_energy = 0.55
	ember.omni_range = 5.0
	ember.position = Vector3(0, 1.3, 0)
	add_child(ember)
	armor_changed.connect(func(_t: int, _h: int) -> void: _refresh_visual())
	plunge_bounced.connect(func(_pos: Vector3) -> void: air_slash_used = false)
	shield_changed.connect(func(_d: float, _b: bool) -> void: _refresh_visual())
	fsm = StateMachine.new()
	fsm.add("locomotion", LocomotionStateScript.new())
	fsm.add("aerial", AerialStateScript.new())
	fsm.add("melee", MeleeStateScript.new())
	fsm.add("heavy_chop", HeavyChopStateScript.new())
	fsm.add("plunge", PlungeStateScript.new())
	fsm.add("mantle", MantleStateScript.new())
	fsm.add("guard", GuardStateScript.new())
	fsm.add("draw_soul_weapon", DrawSoulWeaponStateScript.new())
	fsm.add("soul_swing", SoulSwingStateScript.new())
	fsm.add("dodge", DodgeStateScript.new())
	fsm.add("hurt", HurtStateScript.new())
	fsm.add("dead", DeadStateScript.new())
	fsm.start("locomotion", self)
	_refresh_visual()

## Unpause button bleed (2026-12-02): every menu exit path
## (Title PLAY, Pause RESUME, Shrine Shop CLOSE, game-over
## retry) just sets get_tree().paused = false, which delivers
## NOTIFICATION_UNPAUSED before the next physics tick. The
## button that clicked the menu (Cross / Space / Circle) is
## still held at that moment, so: (1) snapshot held buttons
## in the input handler — a held button cannot produce a
## rising edge until released and re-pressed; (2) clear any
## stale input buffers so nothing queued before the pause
## can fire on the first live frame either. Zero UI-to-player
## coupling: the menus never touch the player.
func _notification(what: int) -> void:
	if what == NOTIFICATION_UNPAUSED:
		input_handler.sync_held()
		jump_buffer_age = -1.0
		attack_buffered = false
		heavy_buffered = false
		dodge_buffered = false
		plunge_requested = false

## Armor sets + shield mesh follow state (Phase 3 visuals).
func _refresh_visual() -> void:
	if body_pivot == null or armor == null:
		return
	var vis: Node3D = body_pivot.get_node_or_null("Visual")
	if vis == null:
		return
	vis.get_node("GoldSet").visible = armor.tier == ArmorState.Tier.GOLD
	vis.get_node("SilverSet").visible = armor.tier == ArmorState.Tier.SILVER
	vis.get_node("BoxersSet").visible = armor.tier == ArmorState.Tier.BOXERS or armor.tier == ArmorState.Tier.DEAD
	vis.get_node("ShieldMesh").visible = not shield_broken and not shield_in_flight

func set_move(v: Vector2) -> void: move_input = v
func do_jump_press() -> void: jump_buffer_age = 0.0

## The interactable whose prompt is currently up (today only
## the shrine registers). Registration IS the prompt state for
## PlayerInput's Cross context split: it is set when the
## prompt appears and cleared when the interactable is used
## or the knight walks away, so the next jump press jumps.
var current_interactable: Node = null

func register_interactable(n: Node) -> void:
	current_interactable = n

func unregister_interactable(n: Node) -> void:
	if current_interactable == n:
		current_interactable = null

func interact_prompt_active() -> bool:
	return current_interactable != null and is_instance_valid(current_interactable)

## One interact press, delivered by PlayerInput when a jump
## press lands with a prompt up. The registration is consumed
## BEFORE the call, so the prompt state clears even if the
## target's interact() is a no-op — the press fires once.
func do_interact_press() -> bool:
	if not interact_prompt_active():
		return false
	var target: Node = current_interactable
	current_interactable = null
	if target.has_method("interact"):
		target.interact()
	return true

## One tick of an action buffer's life: a consumed/cleared flag
## resets its age; a live flag expires at cfg.action_buffer_seconds.
func _age_buffer(age: float, flag: bool, delta: float) -> Array:
	if age < 0.0:
		return [age, flag]
	if not flag:
		return [-1.0, flag]
	age += delta
	if age > cfg.action_buffer_seconds:
		return [-1.0, false]
	return [age, flag]
func do_attack_press() -> void:
	attack_buffered = true
	attack_buffer_age = 0.0
func do_heavy_attack_press() -> void:
	heavy_buffered = true
	heavy_buffer_age = 0.0
func do_plunge_press() -> void: plunge_requested = true
func do_guard(held: bool) -> void:
	# No shield on the arm, no guard stance (Phase A).
	guard_held = held and not shield_in_flight

## ShieldBoomerang calls home: one disc has returned or died.
## The arm is whole again only when the LAST disc lands;
## idempotent against respawn having already restored it.
func notify_shield_returned() -> void:
	if shield_discs_out > 0:
		shield_discs_out -= 1
	if shield_discs_out > 0 or not shield_in_flight:
		return
	shield_in_flight = false
	var sm: Node3D = get_node_or_null("BodyPivot/Visual/ShieldMesh") as Node3D
	if sm != null:
		# A shield that broke on the throw stays off the arm
		# until a shrine repairs it.
		sm.visible = not shield_broken
	shield_returned.emit()
func do_dodge_press() -> void:
	dodge_buffered = true
	dodge_buffer_age = 0.0

## Whole Soul Weapon charges currently banked (pure pool math).
func soul_charges() -> int:
	return CombatMath.soul_charges(spirits, cfg)

## Soul Weapon toggle (Part 1): drawn -> sheath early; stowed
## -> begin the committed draw, but only from a grounded idle
## stance and only with at least one charge banked. A press
## anywhere else is ignored (never buffered into a surprise).
func do_soul_weapon_press() -> void:
	if armor == null or armor.is_dead() or fsm == null:
		return
	if soul_weapon_active:
		sheath_soul_weapon()
		return
	if fsm.current_name != "locomotion" or soul_charges() < 1:
		return
	fsm.transition("draw_soul_weapon", self)

func sheath_soul_weapon() -> void:
	if not soul_weapon_active:
		return
	soul_weapon_active = false
	soul_weapon_sheathed.emit()

func toggle_lock_on() -> void:
	if rig.lock_target and is_instance_valid(rig.lock_target):
		rig.lock_target = null
		return
	var best: Node3D = null
	var best_d: float = 20.0
	for e in get_tree().get_nodes_in_group("enemies"):
		var d: float = global_position.distance_to(e.global_position)
		if d < best_d:
			best_d = d
			best = e
	if best == null:
		for n in get_tree().get_nodes_in_group("lockable"):
			var d2: float = global_position.distance_to(n.global_position)
			if d2 < best_d:
				best_d = d2
				best = n
	rig.lock_target = best

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	if event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

func _physics_process(delta: float) -> void:
	# Fall-out-of-world safety net: below cfg.void_kill_y there is
	# no floor by design anywhere — that is a death + checkpoint
	# respawn, never an endless fall (a seam hole soft-locked a
	# hands-on play run). The trigger fires once per life
	# (death_seq < 0). A corpse that slides under the line
	# mid-beat is PARKED — velocity zeroed, no input, no gravity,
	# no slide — but fsm.update still ticks every frame: the old
	# unconditional return here froze DeadState before its
	# 1.85 s timer finished, so complete_respawn never fired
	# and the run soft-locked under the world (live WebGL2 P0,
	# 2026-12-01).
	if global_position.y < cfg.void_kill_y and death_seq < 0.0:
		PlayerCombat.die(self)
	if fsm.current_name == "dead" and global_position.y <= cfg.void_kill_y:
		velocity = Vector3.ZERO
		fsm.update(self, delta)
		return
	if global_position.y < cfg.void_kill_y and death_seq >= 0.0:
		return
	if not input_locked_for_test:
		input_handler.poll(self, delta)
	# Hitstop freezes the world-step but PRESERVES velocity: the plunge
	# bounce (or any knockback) resumes in full when hitstop expires.
	if hitstop_left > 0.0:
		hitstop_left -= delta
		return
	if is_on_floor():
		time_since_grounded = 0.0
		jumps_used = 0
	else:
		time_since_grounded += delta
	if jump_buffer_age >= 0.0:
		jump_buffer_age += delta
		if jump_buffer_age > cfg.jump_buffer + 0.05:
			jump_buffer_age = -1.0
	var ab: Array = _age_buffer(attack_buffer_age, attack_buffered, delta)
	attack_buffer_age = ab[0]
	attack_buffered = ab[1]
	var hb: Array = _age_buffer(heavy_buffer_age, heavy_buffered, delta)
	heavy_buffer_age = hb[0]
	heavy_buffered = hb[1]
	var db: Array = _age_buffer(dodge_buffer_age, dodge_buffered, delta)
	dodge_buffer_age = db[0]
	dodge_buffered = db[1]
	if hurt_left > 0.0:
		hurt_left -= delta
	if dodge_cooldown_left > 0.0:
		dodge_cooldown_left -= delta
	_tick_invuln(delta)
	if fsm.current_name != "melee" and combo_step > 0:
		combo_idle_time += delta
		if combo_idle_time > cfg.combo_idle_reset_seconds:
			combo_step = 0
	shield_time_since_hit += delta
	# NO shield auto-regeneration (Kazuo, 2026-11-30 23:29: he
	# was not expecting the shield to repair itself). Blocked
	# damage is permanent until a shrine repairs the shield -
	# free at every checkpoint, or the shop's Repair offering.
	velocity.y -= cfg.gravity * delta
	if fsm.current_name == "guard":
		guard_age += delta
	else:
		guard_age = 0.0
	fsm.update(self, delta)
	var was_on_floor: bool = is_on_floor()
	move_and_slide()
	# Lethal falls (Kazuo, 2026-11-30 23:29): dropping from a
	# real height kills on landing, it does not slap a tier.
	# The measure is the fall's actual height - the peak of
	# this airborne stretch vs the landing point. An earlier
	# impact-velocity version false-triggered when a teleport
	# landed a body that was already falling fast elsewhere
	# (run_combat's crow segment, impact -23 m/s from 0.3 m);
	# height cannot lie that way, and every designed drop in
	# the stage is under ~7 m. The Plunge is exempt: falling
	# fast on purpose is its whole job.
	if is_on_floor():
		if not was_on_floor and fall_peak_y - global_position.y >= cfg.lethal_fall_height \
				and death_seq < 0.0 and fsm.current_name != "plunge":
			PlayerCombat.die(self)
			return
		fall_peak_y = global_position.y
	elif was_on_floor:
		# A new airborne stretch starts at this height. Resetting
		# on the transition (not just tracking the max) keeps a
		# teleport out of a high place from poisoning the next
		# landing - the peak belongs to THIS stretch only.
		fall_peak_y = global_position.y
	else:
		fall_peak_y = maxf(fall_peak_y, global_position.y)
	# Anchor for the gold grave: the last solid, non-crumbling ground
	# stood on, so a death in acid or the void never strands the grave.
	if is_on_floor() and get_slide_collision_count() > 0:
		var col := get_last_slide_collision().get_collider() as Node
		if col != null and not col.is_in_group("crumbling"):
			last_safe_ground_pos = global_position
	_face_movement(delta)

## Post-hit i-frames tick independently of the hurt stun, with a ~12 Hz
## visibility blink on the hero visual while they last.
func _tick_invuln(delta: float) -> void:
	if hurt_invuln_left > 0.0:
		hurt_invuln_left -= delta
	if invuln_left > 0.0:
		invuln_left -= delta
		var vis: Node3D = body_pivot.get_node_or_null("Visual") if body_pivot else null
		if vis:
			vis.visible = invuln_left <= 0.0 or int(invuln_left * 12.0) % 2 == 0
	elif body_pivot:
		var vis2: Node3D = body_pivot.get_node_or_null("Visual")
		if vis2 and not vis2.visible:
			vis2.visible = true

func apply_horizontal(delta: float, control: float) -> void:
	var wish: Vector3 = rig.wish_direction(move_input) if rig else Vector3(move_input.x, 0, move_input.y)
	var speed: float = cfg.move_speed * armor.speed_multiplier(cfg) * control
	var accel: float = cfg.acceleration * maxf(control, 0.35)
	var v: Vector3 = MovementMath.approach_horizontal(velocity, wish, speed, accel, delta)
	velocity.x = v.x
	velocity.z = v.z

func consume_jump_if_possible() -> bool:
	if not MovementMath.can_jump(jumps_used, is_on_floor(), time_since_grounded, jump_buffer_age, cfg):
		return false
	jump_buffer_age = -1.0
	velocity.y = cfg.jump_velocity if jumps_used == 0 else cfg.jump_velocity * cfg.double_jump_scale
	jumps_used += 1
	return true

## World/static geometry a mantle may grab: static bodies, CSG
## shapes (gym floors, stage props) and animatable platforms.
## Character bodies (enemies, the player) are never ledges.
func _is_world_collider(c: Object) -> bool:
	return c is StaticBody3D or c is CSGShape3D or c is AnimatableBody3D

func land() -> void:
	jumps_used = 0
	air_slash_used = false
	pogo_chain = 0  # Pogo chain only survives while airborne.

func try_mantle() -> bool:
	var low: RayCast3D = $BodyPivot/MantleLow
	var high: RayCast3D = $BodyPivot/MantleHigh
	var top: RayCast3D = $BodyPivot/MantleTop
	if low == null or not low.is_colliding() or high.is_colliding():
		return false
	if not top.is_colliding():
		return false
	# Perimeter boundary walls (and their invisible blockers) are never
	# mantleable: the arena edge is a hard seal, not a ledge.
	var low_col := low.get_collider() as Node
	var top_col := top.get_collider() as Node
	if (low_col != null and low_col.is_in_group("perimeter_wall")) or (top_col != null and top_col.is_in_group("perimeter_wall")):
		return false
	# Ledges are world geometry only (Phase E launch bug): a live
	# enemy's capsule is NOT a mantle target — the knight could
	# mantle onto a skeleton's head, ride its capsule, and get
	# pinballed by the bounce/mantle cycle on a moving body.
	if not _is_world_collider(low_col) or not _is_world_collider(top_col):
		return false
	var ledge_y: float = top.get_collision_point().y
	if not MovementMath.can_mantle(ledge_y - global_position.y, cfg):
		return false
	var fwd: Vector3 = -body_pivot.global_transform.basis.z
	fwd.y = 0.0
	# Phase B: no teleport — capture the arc and hand over to the
	# mantle state, which lands the knight on the ledge top.
	mantle_from = global_position
	mantle_to = global_position
	mantle_to.y = ledge_y + 0.05
	mantle_to += fwd.normalized() * 0.55
	velocity = Vector3.ZERO
	fsm.transition("mantle", self)
	return true

func _face_movement(delta: float) -> void:
	var h: Vector3 = Vector3(velocity.x, 0, velocity.z)
	if h.length() < 0.4:
		return
	body_pivot.rotation.y = CameraMath.step_yaw(body_pivot.rotation.y, atan2(-h.x, -h.z), 20.0 * delta)

## Shield Boomerang (unified durability): throws spend the shield
## bar itself; melee kills and timed parries restore it. There is
## no transformation and no invulnerable mode anymore.
# Vitals delegators (implementation: player_vitals.gd).
func restore_shield(amount: float) -> void: PlayerVitals.restore_shield(self, amount)

func try_throw_shield() -> bool: return PlayerCombat.try_throw_shield(self)

func add_spirits(n: int) -> void: PlayerVitals.add_spirits(self, n)

# Gold perk delegator (implementation: player_gold.gd).
func gold_shockwave(skip: Node = null) -> void: PlayerGold.gold_shockwave(self, skip)

# Relic delegators (implementation: player_relics.gd / relic_state.gd).
func quake_shockwave(skip: Node = null) -> void: PlayerRelics.quake_shockwave(self, skip)

func grant_relic(relic_id: String) -> void: PlayerVitals.grant_relic(self, relic_id)

func add_life() -> void: PlayerVitals.add_life(self)

func notify_storm_arc(from_pos: Vector3, to_pos: Vector3) -> void:
	storm_arc.emit(from_pos, to_pos)

## Deferred half of PlayerCombat.die: the shrine respawn itself,
## called by DeadState when the death beat finishes.
func complete_respawn() -> void: PlayerCombat.respawn(self)

func add_gold(n: int) -> void: PlayerVitals.add_gold(self, n)

func set_checkpoint(pos: Vector3) -> void:
	# The checkpoint chime (hooked to checkpoint_set) is for the
	# MARKING moment only: re-touching the shrine that already
	# holds the checkpoint must stay silent (Kazuo, 2026-12-01).
	# The shrine calls this on every entry, so the change test
	# lives here, at the source.
	var changed: bool = checkpoint_position.distance_squared_to(pos) > 0.04
	checkpoint_position = pos
	if changed:
		checkpoint_set.emit(pos)

func bank_gold() -> void: PlayerVitals.bank_gold(self)

func acquire_gate_key() -> void: PlayerVitals.acquire_gate_key(self)

func restore_armor() -> void: PlayerVitals.restore_armor(self)

func upgrade_armor() -> void: PlayerVitals.upgrade_armor(self)

func repair_shield() -> void: PlayerVitals.repair_shield(self)

func shrine_facts() -> Dictionary: return PlayerVitals.shrine_facts(self)

func apply_shrine_offering(item_id: String) -> bool: return PlayerVitals.apply_shrine_offering(self, item_id)
# Combat delegators (implementation: player_combat.gd).
func perform_swing_hit() -> void: PlayerCombat.perform_swing_hit(self)
func perform_swing_hit_swept(hit_ids: Array, announce: bool) -> void: PlayerCombat.perform_swing_hit_swept(self, hit_ids, announce)
func begin_swing_step() -> void: PlayerCombat.begin_swing_step(self)
func perform_heavy_chop() -> void: PlayerCombat.perform_heavy_chop(self)
func perform_heavy_chop_swept(hit_ids: Array, announce: bool) -> void: PlayerCombat.perform_heavy_chop_swept(self, hit_ids, announce)
func perform_soul_swing() -> void: PlayerCombat.perform_soul_swing(self)
func perform_soul_swing_swept(hit_ids: Array, announce: bool) -> void: PlayerCombat.perform_soul_swing_swept(self, hit_ids, announce)
func begin_heavy_step() -> void: PlayerCombat.begin_heavy_step(self)
func perform_spin_slash() -> void: PlayerCombat.perform_spin_slash(self)
func perform_air_slash() -> void: PlayerCombat.perform_air_slash(self)
func plunge_strike() -> bool: return PlayerCombat.plunge_strike(self)
func take_damage(tiers: int, from_pos: Vector3, kind: String = "") -> String:
	var res: String = PlayerCombat.take_damage(self, tiers, from_pos, kind)
	# Controller rumble: damage thumps, a parry snaps, a block knocks.
	match res:
		"hurt":
			_rumble(0.3, 0.85, 0.30)
		"dead":
			_rumble(0.6, 1.0, 0.5)
		"parried":
			_rumble(0.55, 0.15, 0.12)
		"blocked":
			_rumble(0.25, 0.5, 0.15)
	return res

func _rumble(weak: float, strong: float, dur: float) -> void:
	for dev in Input.get_connected_joypads():
		Input.start_joy_vibration(dev, weak, strong, dur)
