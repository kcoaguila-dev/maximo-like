class_name GateKey
extends Node3D

## Cached once, loaded lazily at runtime (same compile-order
## quirk as EnemyBase — a const preload of tuning.tres here
## breaks static references to this class's chain).
static var _tuning_cache: TuningConfig = null
static func tuning_cfg() -> TuningConfig:
	if _tuning_cache == null:
		_tuning_cache = load("res://config/tuning.tres")
	return _tuning_cache

signal collected
## The Belfry Key (Part 2): pops out of the fallen Crypt
## Captain, bounces once on the floor, then magnet-collects
## into the player. Claiming sets has_gate_key on the knight
## (acquire_gate_key fires gate_key_acquired — the CLAIMED
## banner and chime ride that signal) and frees the key.
## Physics mirror the LootOrb's shape so pickups feel like
## one family; the key itself never times out.

var vel: Vector3 = Vector3.ZERO
var floor_y: float = 0.0
var age: float = 0.0
var bounced: bool = false
var target = null
var _claimed: bool = false
var _spin: Node3D = null

func _ready() -> void:
	add_to_group("gate_key")
	_spin = get_node_or_null("Key")

func setup(from_pos: Vector3, ground_y: float, player) -> void:
	target = player
	floor_y = ground_y
	global_position = from_pos + Vector3(0, 1.1, 0)
	var rng := RandomNumberGenerator.new()
	rng.seed = randi()
	vel = Vector3(rng.randf_range(-1.2, 1.2), rng.randf_range(3.4, 4.4), rng.randf_range(-1.2, 1.2))

func _physics_process(delta: float) -> void:
	if _claimed:
		return
	age += delta
	if _spin != null:
		_spin.rotation.y += delta * 2.2
	if target == null or not is_instance_valid(target):
		return
	var cfg: TuningConfig = tuning_cfg()
	if age < cfg.gate_key_bounce_seconds:
		vel.y -= 16.0 * delta
		global_position += vel * delta
		if global_position.y < floor_y + 0.3:
			global_position.y = floor_y + 0.3
			if not bounced:
				bounced = true
				vel.y = absf(vel.y) * 0.35
				vel.x *= 0.6
				vel.z *= 0.6
			else:
				vel.y = 0.0
		return
	var to: Vector3 = target.global_position + Vector3(0, 1.0, 0) - global_position
	if to.length() < 0.6:
		_claim()
		return
	global_position += to.normalized() * cfg.gate_key_magnet_speed * delta

func _claim() -> void:
	_claimed = true
	if target != null and is_instance_valid(target) and target.has_method("acquire_gate_key"):
		target.acquire_gate_key()
	collected.emit()
	queue_free()
