class_name BelfryCrow
extends EnemyBase
## Aerial swooper (the roster's 4th archetype): orbits its anchor,
## telegraphs with spread wings and an orange glow, then dives at the
## player's locked position. 10 hp — one air slash, boomerang, pogo or
## parry swat ends it. Zero gravity; the inherited blob shadow projects
## straight down so its X/Z can be read from the ground.

signal swoop_started

var state: String = "hover"
var _anchor: Vector3
var _t: float = 0.0
var _angle: float = 0.0
var _flap: float = 0.0
var _dive_dir: Vector3 = Vector3.ZERO
var _dive_from: Vector3 = Vector3.ZERO
var _dive_span: float = 0.0
var _hit_done: bool = false
var _wing_l: Node3D
var _wing_r: Node3D

func _init() -> void:
	hp_max = 10
	aggro_range = 17.0
	attack_cooldown = 1.8
	telegraph_time = 0.55
	spirit_value = 3
	gold_value = 6
	move_speed = 4.4

## Hover immunity: while hovering / winding up, low ground swings
## whistle underneath — only air slashes, plunges, heavy hits (the
## boomerang, spin, parry swat) connect. Swoop and recovery are low
## enough to be hit by anything.
func take_hit(damage: int, attacker_pos: Vector3, opts: Dictionary = {}) -> bool:
	if not dead and damage > 0 and (state == "hover" or state == "windup") \
			and not bool(opts.get("heavy", false)) \
			and not bool(opts.get("plunge", false)) \
			and not bool(opts.get("air", false)):
		hit_blocked.emit(global_position, false)
		return false
	return super.take_hit(damage, attacker_pos, opts)

func _ready() -> void:
	super._ready()
	# The anchor is captured on the first physics frame, not here:
	# spawners (and tests) place the crow after add_child runs _ready.
	_wing_l = get_node_or_null("Body/WingL")
	_wing_r = get_node_or_null("Body/WingR")
	cooldown = 0.6

var _anchored: bool = false

func _physics_process(delta: float) -> void:
	if not _anchored:
		_anchored = true
		_anchor = global_position
	# Hit-flash restore (this override replaces the base process).
	if _flash_left > 0.0:
		_flash_left -= delta
		if _flash_left <= 0.0:
			for mi in _telegraph_meshes:
				if mi.material_override and _base_albedos.has(mi):
					mi.material_override.albedo_color = _base_albedos[mi]
	if dead:
		return
	# Dual-sided hitstop (Phase B): this override replaces the
	# base process, so the freeze ticks here instead.
	if hitstop_left > 0.0:
		hitstop_left -= delta
		return
	_flap += delta
	_animate_wings()
	if stagger > 0.0:
		stagger -= delta
		velocity *= 0.9
		move_and_slide()
		return
	if player == null or not is_instance_valid(player):
		_hover(delta)
		move_and_slide()
		return
	cooldown -= delta
	match state:
		"hover":
			_hover(delta)
			if cooldown <= 0.0 and global_position.distance_to(player.global_position) <= aggro_range:
				state = "windup"
				_t = 0.0
				windup = 0.0
		"windup":
			_t += delta
			velocity = velocity.lerp(Vector3.ZERO, 0.2)
			var to_p: Vector3 = player.global_position - global_position
			to_p.y = 0.0
			_face(to_p.normalized())
			windup = _t
			_apply_telegraph(clampf(_t / telegraph_time, 0.0, 1.0))
			if _t >= telegraph_time:
				windup = -1.0
				_clear_telegraph()
				_dive_dir = (player.global_position + Vector3(0, 0.7, 0) - global_position).normalized()
				_dive_from = global_position
				_dive_span = global_position.distance_to(player.global_position + Vector3(0, 0.7, 0))
				_hit_done = false
				state = "swoop"
				swoop_started.emit()
				_t = 0.0
		"swoop":
			_t += delta
			# Reach fix (Kazuo, 2026-12-01: "crow attack distance
			# way too short"): the old swoop was a fixed 0.65 s
			# timer — 5.5 m of travel against a 12 m trigger, so
			# most dives fell short and broke off. The swoop now
			# flies its locked span (+2 m past the target), steers
			# gently onto the player's live position early in the
			# dive, and catches with a wider 1.7 m sphere.
			if _t < 0.4 and is_instance_valid(player):
				var want: Vector3 = (player.global_position + Vector3(0, 0.7, 0) - global_position).normalized()
				_dive_dir = _dive_dir.slerp(want, clampf(delta * 2.6, 0.0, 1.0)).normalized()
			velocity = _dive_dir * 9.5
			if not _hit_done and global_position.distance_to(player.global_position + Vector3(0, 0.7, 0)) <= 1.7:
				_hit_done = true
				if player.take_damage(1, global_position) == "parried":
					take_hit(999, player.global_position, {"heavy": true})
					return
			if global_position.distance_to(_dive_from) >= _dive_span + 2.0 or _t >= 2.2:
				state = "recover"
				cooldown = attack_cooldown
		"recover":
			var to_a: Vector3 = _anchor - global_position
			velocity = to_a.normalized() * move_speed if to_a.length() > 0.4 else Vector3.ZERO
			if to_a.length() <= 0.4:
				state = "hover"
	move_and_slide()

func _hover(delta: float) -> void:
	_angle += delta * 0.7
	var target: Vector3 = _anchor + Vector3(cos(_angle) * 1.6, sin(_flap * 2.0) * 0.15, sin(_angle) * 1.6)
	velocity = (target - global_position) * 3.0
	var h: Vector3 = Vector3(velocity.x, 0, velocity.z)
	if h.length() > 0.2:
		_face(h.normalized())

func _animate_wings() -> void:
	if _wing_l == null:
		return
	var spread: float = 0.45 if state == "windup" else 0.0
	var flap: float = sin(_flap * 11.0) * 0.55 + spread
	_wing_l.rotation.z = 0.45 + flap
	_wing_r.rotation.z = -0.45 - flap
