class_name ShieldBoomerang
extends Node3D
## Spinning shield projectile (Death's Door pivot): flies straight out to
## cfg.throw_max_range, then homes back to the player and frees itself.
## Each leg hits each enemy once (heavy: cracks Boneguard shields,
## kills Spitter turrets across gaps) and shatters breakable graves —
## the hit set clears at the turnaround, so the return leg is a
## second pass, not a fly-through. Kill credit flows through
## PlayerCombat.reward_kill like a melee kill.
## Ignition (Phase C): passing a lit brazier (or owning the
## Flameblade) sets the disc ablaze — hotter damage, and it
## lights unlit braziers, detonates oil braziers and rings
## bells it passes, plunge bells included.

var cfg: TuningConfig
var _owner = null
var _dir: Vector3 = Vector3.FORWARD
var _returning: bool = false
var _traveled: float = 0.0
var _life: float = 0.0
var _hit: Array = []
var _ignited: bool = false

@onready var disc: MeshInstance3D = $Disc

## The knight who threw this disc (respawn frees a dead life's
## discs by owner so they can never come home to the next life).
func belongs_to(player) -> bool:
	return _owner != null and _owner == player

func launch(owner_player, dir: Vector3) -> void:
	if owner_player != null and owner_player.relics != null \
			and owner_player.relics.has("storm_boomerang"):
		PlayerRelics._tint(get_node_or_null("Disc") as MeshInstance3D, Color(0.45, 0.8, 1.0), 0.9)
	_owner = owner_player
	cfg = owner_player.cfg
	_dir = dir.normalized()
	look_at(global_position + _dir, Vector3.UP)
	# Cinder Disc base: a Flameblade owner's throws leave the
	# hand already burning.
	if owner_player != null and owner_player.relics != null \
			and owner_player.relics.has(RelicState.FLAMEBLADE):
		_set_ignited()

func _physics_process(delta: float) -> void:
	if _owner == null or cfg == null:
		return
	_life += delta
	if _life > 4.0:
		queue_free()
		return
	disc.rotate_object_local(Vector3.FORWARD, 20.0 * delta)
	if not _returning:
		var step: float = cfg.throw_speed * delta
		global_position += _dir * step
		_traveled += step
		_check_hits()
		_check_proximity()
		if _traveled >= cfg.throw_max_range:
			_returning = true
			# Fresh pass: everything the disc meets on the way
			# home is a new target, once.
			_hit.clear()
	else:
		var target: Vector3 = _owner.global_position + Vector3(0, 1.2, 0)
		var to: Vector3 = target - global_position
		global_position += to.normalized() * cfg.throw_speed * 1.15 * delta
		_check_hits()
		_check_proximity()
		if to.length() < 0.7:
			queue_free()
			return

func _damage() -> int:
	if _ignited:
		return int(round(float(cfg.throw_damage) * cfg.disc_ignite_damage_mult))
	return cfg.throw_damage

func _check_hits() -> void:
	var opts: Dictionary = {"heavy": true, "plunge": false, "ignited": _ignited}
	for e in get_tree().get_nodes_in_group("enemies"):
		if e in _hit:
			continue
		if global_position.distance_to(e.global_position + Vector3(0, 0.8, 0)) < 1.0:
			_hit.append(e)
			if e.take_hit(_damage(), global_position, opts):
				PlayerCombat.reward_kill(_owner, e)
			_storm_chain(e)
	for b in get_tree().get_nodes_in_group("breakable"):
		if b in _hit:
			continue
		if global_position.distance_to(b.global_position + Vector3(0, 0.7, 0)) < 1.0:
			_hit.append(b)
			b.take_hit(_damage(), global_position, opts)

## Ignition exchanges on the ground plane (the same measure
## the plunge shockwaves use): braziers light the disc or are
## lit by it, oil detonates, bells ring — each within
## cfg.disc_ignite_radius of the disc's flight line.
func _check_proximity() -> void:
	var here := Vector2(global_position.x, global_position.z)
	var r: float = cfg.disc_ignite_radius
	for b in get_tree().get_nodes_in_group("brazier"):
		if here.distance_to(Vector2(b.global_position.x, b.global_position.z)) <= r:
			if b.lit and not _ignited:
				_set_ignited()
			elif _ignited and not b.lit:
				b.ignite()
	if not _ignited:
		return
	for o in get_tree().get_nodes_in_group("oil_brazier"):
		if not o.exploded and here.distance_to(Vector2(o.global_position.x, o.global_position.z)) <= r:
			o.take_hit(1, global_position, {"heavy": true})
	for s in get_tree().get_nodes_in_group("switch"):
		if s is BellSwitch and not s.has_rung \
				and here.distance_to(Vector2(s.global_position.x, s.global_position.z)) <= r:
			s.take_hit(_damage(), global_position, {"heavy": true, "plunge": false, "ignited": true})

func _set_ignited() -> void:
	if _ignited:
		return
	_ignited = true
	# Orange fire tint (over the storm cyan if both apply) plus
	# a simple CPU-particle flame trail: WebGL2-safe, no shaders.
	PlayerRelics._tint(disc, Color(1.0, 0.5, 0.12), 1.2)
	var trail := CPUParticles3D.new()
	trail.name = "IgniteTrail"
	trail.amount = 14
	trail.lifetime = 0.3
	trail.local_coords = false
	trail.direction = Vector3(0, 1, 0)
	trail.spread = 30.0
	trail.gravity = Vector3(0, 0.6, 0)
	trail.initial_velocity_min = 0.1
	trail.initial_velocity_max = 0.35
	var quad := QuadMesh.new()
	quad.size = Vector2(0.16, 0.16)
	var qm := StandardMaterial3D.new()
	qm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	qm.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	qm.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	qm.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	qm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	qm.albedo_texture = load("res://assets/textures/flame_soft.png")
	qm.albedo_color = Color(1.0, 0.62, 0.25, 0.9)
	quad.material = qm
	trail.mesh = quad
	add_child(trail)

## Storm Boomerang relic: a hit arcs lightning to the 2 nearest
## other living enemies within relic_storm_radius of the struck
## enemy. The chain itself lives in PlayerRelics.storm_chain —
## the Tempest Counter parry fires the very same arcs.
func _storm_chain(primary) -> void:
	PlayerRelics.storm_chain(_owner, primary)
