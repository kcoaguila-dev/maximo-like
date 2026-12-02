class_name CameraRig
extends Node3D
## Orbit camera: yaw/pitch on this rig, SpringArm handles wall collision,
## soft lock-on steers yaw toward the target (CameraMath, pure).

var cfg: TuningConfig
var yaw: float = 0.0
var pitch: float = -0.16
var lock_target: Node3D = null
var trauma: float = 0.0
var _last_armor_tier: int = -1
var _manual_look_left: float = 0.0
var _smooth_pos: Vector3 = Vector3.ZERO
var _smooth_init: bool = false
var _hero_faded: bool = false
var _hero_hidden: bool = false
var _hero_meshes: Array = []
# FOV juice (Phase D): _base_fov is the camera's authored FOV;
# _fov_kick is the live additive kick (dodge/plunge state-driven,
# heavy hits pulse it via _heavy_kick_left). _bias_rot is the
# smoothed lock-on framing offset applied to the camera itself.
var _base_fov: float = 75.0
var _fov_kick: float = 0.0
var _heavy_kick_left: float = 0.0
var _bias_rot: Vector3 = Vector3.ZERO

@onready var spring: SpringArm3D = $SpringArm3D
@onready var cam: Camera3D = $SpringArm3D/Shake/Camera3D

func _ready() -> void:
	cfg = load("res://config/tuning.tres")
	_base_fov = cam.fov
	spring.spring_length = cfg.camera_distance
	# A swept sphere catches thin geometry (fence rails, gravestone
	# edges) that the default ray cast slips past — the camera used
	# to exit through fences before the arm ever shortened.
	var ball := SphereShape3D.new()
	ball.radius = 0.28
	spring.shape = ball
	pitch = cfg.camera_default_pitch
	position.y = cfg.camera_pivot_height
	_connect_shake_sources()

## Trauma shake: add_shake(amount) accumulates (clamped 0..1); _process
## decays it and jitters the camera inside its Shake wrapper, restoring
## Vector3.ZERO exactly when trauma reaches 0.
func add_shake(amount: float) -> void:
	trauma = clampf(trauma + amount, 0.0, 1.0)

func _connect_shake_sources() -> void:
	var p = get_parent()
	if p and p.has_signal("hit_landed"):
		# Rig _ready runs before the player's (children first): armor may
		# not exist yet, so the tier baseline starts unset (-1) if so.
		_last_armor_tier = p.armor.tier if p.armor != null else -1
		p.hit_landed.connect(func(_pos: Vector3, heavy: bool, plunge: bool) -> void:
			add_shake(cfg.shake_medium if (heavy or plunge) else cfg.shake_light)
			if heavy:
				_heavy_kick_left = cfg.fov_kick_heavy_hold)
		p.plunge_bounced.connect(func(_pos: Vector3) -> void: add_shake(cfg.shake_medium))
		p.shield_blocked.connect(func(_pos: Vector3, broken: bool) -> void:
			add_shake(cfg.shake_heavy if broken else cfg.shake_medium))
		p.armor_changed.connect(func(tier: int, _hp: int) -> void:
			if _last_armor_tier >= 0 and tier < _last_armor_tier:
				add_shake(cfg.shake_heavy)
			_last_armor_tier = tier)
		if p.has_signal("died"):
			p.died.connect(func() -> void: add_shake(cfg.shake_heavy))
	for e in get_tree().get_nodes_in_group("enemies"):
		if e.has_signal("slam_impacted"):
			e.slam_impacted.connect(func(_pos: Vector3) -> void: add_shake(cfg.shake_heavy))

func rotate_by(dx: float, dy: float) -> void:
	_manual_look_left = cfg.camera_auto_align_delay
	var s: float = cfg.camera_sensitivity * GameSettings.mouse_sensitivity * 200.0 * 0.01
	yaw -= dx * s
	pitch = CameraMath.clamp_pitch(pitch + dy * s, cfg)

## Pure shaping (unit-tested): radial deadzone rescale so the stick
## starts at 0 exactly at the deadzone edge and reaches 1 at full
## tilt, then the sensitivity multiplier (rad/s at full tilt), then
## the user's invert flags.
static func shape_look(raw: Vector2, deadzone: float, sens: float, inv_x: bool, inv_y: bool) -> Vector2:
	var m: float = raw.length()
	if m <= deadzone or m < 0.001:
		return Vector2.ZERO
	var scaled: float = minf((m - deadzone) / (1.0 - deadzone), 1.0)
	var v: Vector2 = raw / m * scaled * sens
	if inv_x:
		v.x = -v.x
	if inv_y:
		v.y = -v.y
	return v

func apply_joy_look(look: Vector2, delta: float) -> void:
	GameSettings.ensure_loaded()
	var v: Vector2 = shape_look(look, GameSettings.deadzone,
			GameSettings.pad_sensitivity, GameSettings.invert_x, GameSettings.invert_y)
	if v == Vector2.ZERO:
		return
	_manual_look_left = cfg.camera_auto_align_delay
	yaw -= v.x * delta
	pitch = CameraMath.clamp_pitch(pitch + v.y * delta, cfg)

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		GameSettings.ensure_loaded()
		_manual_look_left = cfg.camera_auto_align_delay
		var s: float = cfg.camera_sensitivity * GameSettings.mouse_sensitivity
		yaw -= event.relative.x * s
		pitch = CameraMath.clamp_pitch(pitch + event.relative.y * s, cfg)

func _process(delta: float) -> void:
	# Follow smoothing: the rig rides the player's body, which
	# moves on the 60 Hz physics tick, while _process renders
	# at 120/144 Hz or a variable browser rate — riding the
	# body 1:1 makes the world step at 60 Hz under a faster
	# display (micro-stutter). Counter-offset the rig by a
	# smoothed copy of the parent's position so the camera
	# glides continuously between physics steps, on XZ as
	# well as Y (stairs/ledges used to jitter the same way).
	# Rotation (yaw/pitch) is never damped — the stick stays
	# 100% immediate. A warp or respawn (> 4 m away) snaps
	# the anchor outright: teleports never pan across the map.
	var parent_node := get_parent() as Node3D
	if parent_node != null and cfg != null:
		var target: Vector3 = parent_node.global_position
		if not _smooth_init:
			_smooth_pos = target
			_smooth_init = true
		var flat := Vector2(target.x - _smooth_pos.x,
				target.z - _smooth_pos.z)
		if flat.length() > 4.0:
			_smooth_pos = target
		else:
			# Grounded hops converge briskly; airborne
			# follows stay soft.
			var grounded: bool = parent_node is CharacterBody3D \
					and parent_node.is_on_floor()
			var w_y: float = clampf(delta
					* (20.0 if grounded else 9.0), 0.0, 1.0)
			var w_xz: float = clampf(delta
					* (24.0 if grounded else 12.0), 0.0, 1.0)
			_smooth_pos = Vector3(
					lerpf(_smooth_pos.x, target.x, w_xz),
					lerpf(_smooth_pos.y, target.y, w_y),
					lerpf(_smooth_pos.z, target.z, w_xz))
		# _smooth_pos - target is a WORLD-space delta, but
		# position is assigned in the Player's LOCAL frame,
		# and the Player node carries a ~50 deg yaw in the
		# stage scene — assigning the world delta raw would
		# rotate the follow offset diagonally off the motion.
		# Convert into the parent's frame first. (The old
		# Y-only smoothing never hit this: a yaw rotation
		# leaves the Y component unchanged.)
		var local_off: Vector3 = parent_node.global_transform \
				.basis.inverse() * (_smooth_pos - target)
		position = Vector3(local_off.x,
				cfg.camera_pivot_height + local_off.y,
				local_off.z)
	if _manual_look_left > 0.0:
		_manual_look_left -= delta
	if lock_target and is_instance_valid(lock_target):
		var desired: float = CameraMath.yaw_toward_point(global_position, lock_target.global_position)
		yaw = CameraMath.step_yaw(yaw, desired, cfg.lockon_turn_rate * delta)
	elif _manual_look_left <= 0.0:
		_auto_align(delta)
	rotation = Vector3(pitch, yaw, 0.0)
	_update_hero_fade(parent_node)
	if trauma > 0.0:
		trauma = maxf(trauma - cfg.shake_decay * delta, 0.0)
	if cam:
		if trauma > 0.0:
			var m: float = trauma * trauma * cfg.shake_max_offset
			cam.position = Vector3(randf_range(-m, m), randf_range(-m, m), randf_range(-m, m))
		elif cam.position != Vector3.ZERO:
			cam.position = Vector3.ZERO
	_update_fov_and_bias(delta, parent_node)

## FOV kicks + lock-on framing bias (Phase D). Kicks are purely
## additive on the authored FOV and ease back at a tuning rate;
## dodge/plunge hold their kick for the state's duration, heavy
## hits pulse it. The bias leans the camera's own aim a tuning
## fraction of the residual angle toward the lock target — the
## rig's yaw/pitch (and every test that reads them) is untouched.
func _update_fov_and_bias(delta: float, parent_node: Node3D) -> void:
	if cfg == null or cam == null:
		return
	var desired: float = 0.0
	var fsm = parent_node.get("fsm") if parent_node != null else null
	var st: String = String(fsm.get("current_name")) if fsm != null else ""
	if st == "dodge":
		desired = maxf(desired, cfg.fov_kick_dodge)
	elif st == "plunge":
		desired = maxf(desired, cfg.fov_kick_plunge)
	if _heavy_kick_left > 0.0:
		_heavy_kick_left -= delta
		desired = maxf(desired, cfg.fov_kick_heavy)
	_fov_kick = move_toward(_fov_kick, desired, cfg.fov_kick_ease_rate * delta)
	cam.fov = _base_fov + _fov_kick
	var bias_target := Vector3.ZERO
	if lock_target and is_instance_valid(lock_target):
		var to_t: Vector3 = (lock_target.global_position + Vector3(0, 1.0, 0)) - cam.global_position
		if to_t.length() > 0.05:
			# Project in the Shake node's frame, not the camera's:
			# cam.rotation carries last frame's _bias_rot, so the
			# camera's own basis would feed the bias back into the
			# angle it is computed from and damp it.
			var local: Vector3 = cam.get_parent().global_transform.basis.inverse() * to_t.normalized()
			var yaw_off: float = atan2(-local.x, -local.z)
			var pitch_off: float = atan2(local.y, -local.z)
			# cam.rotation is (pitch, yaw, roll): pitch -> x, yaw -> y.
			bias_target = Vector3(
					clampf(pitch_off * cfg.camera_lockon_bias, -0.30, 0.30),
					clampf(yaw_off * cfg.camera_lockon_bias, -0.30, 0.30),
					0.0)
	_bias_rot = _bias_rot.lerp(bias_target, clampf(delta * 8.0, 0.0, 1.0))
	cam.rotation = _bias_rot

## Close-quarters fade: when a wall or prop compresses the spring
## until the camera sits within ~1 m of the knight, the knight
## ghosts to a faint silhouette instead of filling the screen
## (the live-playtest defect: full compression put the camera
## inside his helmet). The sphere cast now bottoms the boom out
## around 1.4 m, so the fade engages below 1.6 m of head
## distance and restores past 2.1 m — hysteresis keeps the
## boundary from flickering.
func _update_hero_fade(parent_node: Node3D) -> void:
	if cam == null or parent_node == null:
		return
	var head: Vector3 = parent_node.global_position + Vector3(0, 1.2, 0)
	var d: float = cam.global_position.distance_to(head)
	if _hero_meshes.is_empty():
		var visual := parent_node.get_node_or_null("BodyPivot/Visual")
		if visual != null:
			_collect_meshes(visual)
	var want: bool = d < 1.6 if not _hero_faded else d < 2.1
	if want != _hero_faded:
		_hero_faded = want
		for mi in _hero_meshes:
			(mi as GeometryInstance3D).transparency = 0.85 if want else 0.0
	# Stage two: truly jammed (camera inside the knight's space)
	# the fresnel rim pass ignores instance transparency, so a
	# ghost still reads as a helmet filling the screen — hide
	# the hero outright until the boom breathes again.
	var hide: bool = d < 0.9 if not _hero_hidden else d < 1.15
	if hide != _hero_hidden:
		_hero_hidden = hide
		for mi in _hero_meshes:
			(mi as MeshInstance3D).visible = not hide

func _collect_meshes(n: Node) -> void:
	if n is MeshInstance3D:
		_hero_meshes.append(n)
	for c in n.get_children():
		_collect_meshes(c)

## Gentle heroic follow: while the player runs with no manual look and
## no lock-on, ease yaw behind their movement heading. Any mouse/stick
## look sets _manual_look_left and suspends this until it expires.
func _auto_align(delta: float) -> void:
	# OFF unless the player opted in (Settings): with a controller the
	# camera must never move on its own.
	GameSettings.ensure_loaded()
	if not GameSettings.auto_align_camera:
		return
	var p = get_parent()
	if p == null or not (p is CharacterBody3D):
		return
	# An input-comfort feature: under scripted control (the test lock
	# that also suspends input polling) the camera stays deterministic.
	if p.get("input_locked_for_test") == true:
		return
	var h := Vector3(p.velocity.x, 0.0, p.velocity.z)
	if h.length() < 1.5:
		return
	# Godot forward is -Z: atan2(-h.x, -h.z) already faces along h.
	# (The old + PI faced the camera backwards into the player and,
	# fighting the stick, read as a runaway 180-degree spin.)
	var behind: float = atan2(-h.x, -h.z)
	yaw = CameraMath.step_yaw(yaw, behind, cfg.camera_auto_align_rate * delta)

## Movement basis from camera yaw: returns world-space wish direction.
func wish_direction(move_input: Vector2) -> Vector3:
	var basis_yaw: Basis = Basis(Vector3.UP, yaw)
	var local: Vector3 = Vector3(move_input.x, 0.0, move_input.y)
	var world: Vector3 = basis_yaw * local
	world.y = 0.0
	return world.normalized() if world.length() > 0.001 else Vector3.ZERO
