class_name EnemyBase
extends CharacterBody3D
## Greybox enemy brain: idle -> chase -> telegraphed strike. Subclasses set
## stats. take_hit() is the single damage entry point (fail-closed: dead
## enemies and non-positive damage do nothing).

signal died(enemy)

var hp_max: int = 30
var hp: int = 30
var move_speed: float = 2.3
var attack_range: float = 1.7
var aggro_range: float = 9.0
var spirit_value: int = 2
var gold_value: int = 5
var telegraph_time: float = 0.5

var player: Node3D = null
var cooldown: float = 0.0
var windup: float = -1.0
var stagger: float = 0.0
var dead: bool = false

func _ready() -> void:
	add_to_group("enemies")
	hp = hp_max
	var ps: Array = get_tree().get_nodes_in_group("player")
	if ps.size() > 0:
		player = ps[0]

func _physics_process(delta: float) -> void:
	if dead:
		return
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
		if windup >= telegraph_time:
			windup = -1.0
			cooldown = 1.1
			if dist <= attack_range + 0.5:
				on_strike(dist)
		move_and_slide()
		return
	if dist <= aggro_range and dist > attack_range:
		var dir: Vector3 = to_p.normalized()
		velocity.x = dir.x * move_speed
		velocity.z = dir.z * move_speed
		_face(dir)
	elif dist <= attack_range and cooldown <= 0.0:
		windup = 0.0
		_face(to_p.normalized())
	else:
		velocity.x = 0.0
		velocity.z = 0.0
	move_and_slide()

## Strike hook: default is a direct hit; the Warden overrides with a slam.
func on_strike(_dist: float) -> void:
	player.take_damage(1, global_position)

func _face(dir: Vector3) -> void:
	if dir.length() > 0.01:
		rotation.y = atan2(-dir.x, -dir.z)

func take_hit(damage: int, attacker_pos: Vector3, opts: Dictionary = {}) -> bool:
	if dead or damage <= 0:
		return false
	hp -= damage
	stagger = 0.25
	var away: Vector3 = global_position - attacker_pos
	away.y = 0.0
	if away.length() > 0.01:
		velocity += away.normalized() * 3.0
	if hp <= 0:
		dead = true
		died.emit(self)
		queue_free()
		return true
	return false
