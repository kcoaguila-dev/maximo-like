class_name CombatVfx
extends Node3D
## Signal-driven combat VFX facade (Phase 5, split in Phase E):
## subscribes to the player's feedback signals on ready and
## routes them to two owned components — SlashVfx (slash arcs,
## spark streaks, bursts, lightning) and DebrisVfx (bone debris,
## armor shards) — plus the impact flasher and the lock-on
## reticle, which stay here. Components spawn their nodes onto
## this node, so child counts keep their leak-check meaning.
## Never mutates gameplay.

var cfg: TuningConfig
var _player = null
var _debris: Array = []
var _spark_pool: Node3D = null
var _last_tier: int = -1
var _reticle: Node3D
var _reticle_time: float = 0.0
var _flasher: ImpactFlasher
var _slash: SlashVfx
var _debris_vfx: DebrisVfx

func _ready() -> void:
	add_to_group("combat_vfx")
	cfg = load("res://config/tuning.tres")
	_slash = SlashVfx.new()
	_slash.host = self
	_slash.setup()
	_debris_vfx = DebrisVfx.new()
	_debris_vfx.host = self
	_flasher = ImpactFlasher.new()
	_flasher.name = "ImpactFlasher"
	add_child(_flasher)
	_flasher.setup(cfg)
	var ps: Array = get_tree().get_nodes_in_group("player")
	if ps.size() == 0:
		# Stage tree order readies CombatVfx BEFORE the Player
		# (enemies likewise fill their group in their own
		# _ready), so the hookup retries deferred — the same
		# pattern as the AudioManager. Without it the whole
		# VFX layer stays dead in the real stage: no slash
		# arcs, no loot fountains, no reticle (caught by the
		# Phase D capture pass, 2026-12-01).
		_wire_world.call_deferred()
		return
	_wire_world()

# --- Component delegators (public VFX surface) ---
func spawn_clang(pos: Vector3) -> void: _slash.spawn_clang(pos)
func spawn_wound_sparks(pos: Vector3) -> void: _slash.spawn_wound_sparks(pos)
func _get_arc_mesh() -> ArrayMesh: return _slash.get_arc_mesh()

func _wire_world() -> void:
	if _player != null:
		return
	var ps: Array = get_tree().get_nodes_in_group("player")
	if ps.size() == 0:
		return
	_player = ps[0]
	_last_tier = _player.armor.tier
	_player.swing_performed.connect(_slash.on_swing)
	_player.hit_landed.connect(func(pos: Vector3, _h: bool, _p: bool) -> void: _slash.spawn_sparks(pos))
	_player.parry_landed.connect(func(pos: Vector3) -> void: _slash.spawn_parry_burst(pos))
	# Impact light pulses (Phase D): parry gold rides the
	# existing parry signal; storm cyan the arc signal; flame
	# amber the presentation-only flame_hit_landed, emitted by
	# PlayerCombat precisely so VFX never reads relic state.
	_player.parry_landed.connect(func(pos: Vector3) -> void:
		_flash_at(pos + Vector3(0, 1.1, 0), cfg.impact_flash_parry_color))
	_player.storm_arc.connect(func(_a: Vector3, b: Vector3) -> void:
		_flash_at(b, cfg.impact_flash_storm_color))
	if _player.has_signal("flame_hit_landed"):
		_player.flame_hit_landed.connect(func(pos: Vector3) -> void:
			_flash_at(pos, cfg.impact_flash_flame_color))
	# Soul Weapon (Part 1): the completed draw flares soul-cyan
	# at the knight — presentation only, off the drawn signal.
	if _player.has_signal("soul_weapon_drawn"):
		_player.soul_weapon_drawn.connect(func() -> void:
			_flash_at(_player.global_position + Vector3(0, 1.2, 0), cfg.impact_flash_storm_color))
	_player.spin_slash_performed.connect(_on_spin_slash)
	_player.plunge_bounced.connect(func(pos: Vector3) -> void: _slash.spawn_sparks(pos))
	_player.armor_changed.connect(_on_armor_changed)
	_player.mantle_landed.connect(_slash.spawn_dust)
	_player.died.connect(func() -> void: _slash.spawn_ember_burst(_player.global_position))
	_player.respawned.connect(_on_player_respawned)
	_player.storm_arc.connect(_slash.spawn_lightning)
	for e in get_tree().get_nodes_in_group("enemies"):
		e.died.connect(_on_enemy_died)
		if e.has_signal("hit_blocked"):
			e.hit_blocked.connect(func(pos: Vector3, _b: bool) -> void: spawn_clang(pos))
		if e.has_signal("struck"):
			e.struck.connect(_slash.on_enemy_struck.bind(e))
	for b in get_tree().get_nodes_in_group("breakable"):
		if b.has_signal("shattered"):
			b.shattered.connect(_on_grave_shattered.bind(b))
		# BuriedChests burst their own LootFountain on plunge now —
		# no secret_found loot hook here (it would double the fountain).
	_reticle = _build_reticle()
	add_child(_reticle)

func _build_reticle() -> Node3D:
	var root := Node3D.new()
	root.name = "LockReticle"
	var rmat := _slash._mat(Color(1.0, 0.72, 0.28, 0.95))
	rmat.cull_mode = BaseMaterial3D.CULL_DISABLED
	var edge := BoxMesh.new()
	edge.size = Vector3(0.51, 0.05, 0.05)
	var corners: Array = [
		[Vector3(0.18, 0.18, 0), -PI / 4.0], [Vector3(0.18, -0.18, 0), PI / 4.0],
		[Vector3(-0.18, -0.18, 0), -PI / 4.0], [Vector3(-0.18, 0.18, 0), PI / 4.0]]
	for c in corners:
		var bar := MeshInstance3D.new()
		bar.mesh = edge
		bar.material_override = rmat
		bar.position = c[0]
		bar.rotation.z = c[1]
		bar.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(bar)
	var chev := BoxMesh.new()
	chev.size = Vector3(0.27, 0.05, 0.05)
	for sgn in [-1.0, 1.0]:
		var bar2 := MeshInstance3D.new()
		bar2.mesh = chev
		bar2.material_override = rmat
		bar2.position = Vector3(0.11 * sgn, -0.62, 0)
		bar2.rotation.z = -0.59 * sgn
		bar2.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(bar2)
	root.visible = false
	return root

func _flash_at(pos: Vector3, color: Color) -> void:
	if _flasher != null and cfg != null:
		_flasher.flash(pos, color, cfg.impact_flash_seconds)

func _on_enemy_died(e) -> void:
	if e is CryptSkeleton:
		_debris_vfx.spawn_bone_debris(e.global_position)
	else:
		_slash.spawn_bone_burst(e.global_position)
	_spawn_loot(e.global_position, e.global_position.y, 3, 2)

func _on_grave_shattered(b) -> void:
	_spawn_loot(b.global_position, b.global_position.y, 2, 1)

func _spawn_loot(pos: Vector3, ground_y: float, n_gold: int, n_spirit: int) -> void:
	if _player == null:
		return
	for i in n_gold:
		var orb := LootOrb.new()
		add_child(orb)
		orb.setup("gold", pos, ground_y, _player)
	for i in n_spirit:
		var orb2 := LootOrb.new()
		add_child(orb2)
		orb2.setup("spirit", pos, ground_y, _player)

func hook_enemy(e) -> void:
	if e.has_signal("died") and not e.died.is_connected(_on_enemy_died):
		e.died.connect(_on_enemy_died)
	if e.has_signal("hit_blocked") and not e.hit_blocked.is_connected(_on_enemy_hit_blocked):
		e.hit_blocked.connect(_on_enemy_hit_blocked)
	if e.has_signal("struck") and not e.struck.is_connected(_slash.on_enemy_struck.bind(e)):
		e.struck.connect(_slash.on_enemy_struck.bind(e))

func _on_enemy_hit_blocked(pos: Vector3, _b: bool) -> void:
	spawn_clang(pos)

func _on_player_respawned() -> void:
	if _player == null:
		return
	var ring := GoldShockwaveRing.new()
	ring.color = Color(0.95, 0.85, 0.45)
	ring.radius_max = 1.6
	ring.duration = 0.45
	add_child(ring)
	ring.global_position = _player.global_position + Vector3(0, 0.25, 0)

func _on_spin_slash(pos: Vector3) -> void:
	var ring := GoldShockwaveRing.new()
	ring.color = Color(0.78, 0.95, 1.0)
	ring.radius_max = _player.cfg.spin_slash_radius if _player else 2.6
	ring.duration = 0.25
	add_child(ring)
	ring.global_position = pos + Vector3(0, 0.4, 0)

func _on_armor_changed(tier: int, _hp: int) -> void:
	if _player == null or _last_tier < 0:
		_last_tier = tier
		return
	if tier != _last_tier:
		var ring := GoldShockwaveRing.new()
		ring.color = Color(1.0, 0.32, 0.25) if tier < _last_tier else Color(1.0, 0.8, 0.25)
		ring.radius_max = 1.6
		ring.duration = 0.3
		add_child(ring)
		ring.global_position = _player.global_position + Vector3(0, 0.25, 0)
		if tier < _last_tier:
			# Armor strip (Phase B): the lost tier's plates burst
			# off the knight and tumble to the ground.
			_debris_vfx.spawn_armor_shards(_player.global_position, _last_tier)
	_last_tier = tier

func _process(delta: float) -> void:
	if _reticle:
		var tgt = null
		if _player and _player.rig:
			tgt = _player.rig.lock_target
		if tgt and is_instance_valid(tgt) and tgt.get("dead") != true:
			_reticle.visible = true
			_reticle.global_position = tgt.global_position + Vector3(0, 2.25, 0)
			# Gentle pulse instead of the old torus spin, and the
			# diamond billboards so it reads from every angle.
			_reticle_time += delta
			var s: float = 1.0 + 0.07 * sin(_reticle_time * 4.2)
			_reticle.scale = Vector3.ONE * s
			var cam: Camera3D = get_viewport().get_camera_3d() if get_viewport() else null
			if cam != null and cam.global_position.distance_squared_to(_reticle.global_position) > 0.04:
				_reticle.look_at(cam.global_position, Vector3.UP)
				_reticle.rotate_y(PI)  # diamond plane faces +Z; look_at aims -Z
		else:
			_reticle.visible = false
	_debris_vfx.tick(delta)
	_slash.tick(delta)
