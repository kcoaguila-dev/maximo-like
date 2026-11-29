class_name ShieldBoomerang
extends Node3D
## Spinning shield projectile (Death's Door pivot): flies straight out to
## cfg.throw_max_range, then homes back to the player and frees itself.
## Outbound only, it hits each enemy once (heavy: cracks Boneguard shields,
## kills Spitter turrets across gaps) and shatters breakable graves.
## Kill credit flows through PlayerCombat.reward_kill like a melee kill.

var cfg: TuningConfig
var _owner = null
var _dir: Vector3 = Vector3.FORWARD
var _returning: bool = false
var _traveled: float = 0.0
var _life: float = 0.0
var _hit: Array = []

@onready var disc: MeshInstance3D = $Disc

func launch(owner_player, dir: Vector3) -> void:
	_owner = owner_player
	cfg = owner_player.cfg
	_dir = dir.normalized()
	look_at(global_position + _dir, Vector3.UP)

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
		if _traveled >= cfg.throw_max_range:
			_returning = true
	else:
		var target: Vector3 = _owner.global_position + Vector3(0, 1.2, 0)
		var to: Vector3 = target - global_position
		if to.length() < 0.7:
			queue_free()
			return
		global_position += to.normalized() * cfg.throw_speed * 1.15 * delta

func _check_hits() -> void:
	for e in get_tree().get_nodes_in_group("enemies"):
		if e in _hit:
			continue
		if global_position.distance_to(e.global_position + Vector3(0, 0.8, 0)) < 1.0:
			_hit.append(e)
			if e.take_hit(cfg.throw_damage, global_position, {"heavy": true, "plunge": false}):
				PlayerCombat.reward_kill(_owner, e)
	for b in get_tree().get_nodes_in_group("breakable"):
		if b in _hit:
			continue
		if global_position.distance_to(b.global_position + Vector3(0, 0.7, 0)) < 1.0:
			_hit.append(b)
			b.take_hit(cfg.throw_damage, global_position, {"heavy": true, "plunge": false})
