class_name AmbushGrave
extends StaticBody3D
## A weathered gravestone that is not a grave but a tripwire: when the
## player closes within trigger_radius it rumbles for 0.35 s, cracks
## open with a dirt burst, and a live CryptSkeleton rises from the spot.
## The spawn is announced via `spawned` (the stage hooks its died into
## the Mastery kill counter) and the VFX/audio hook groups, so a sprung
## ambush behaves exactly like a placed enemy.

signal spawned(enemy)

const SkeletonScene := preload("res://src/entities/enemies/crypt_skeleton.tscn")

var trigger_radius: float = 4.5
var sprung: bool = false
var enemy: Node3D = null

var _state: int = 0  # 0 dormant, 1 rumbling, 2 sprung
var _t: float = 0.0
var _player: Node3D = null
var _dirt: CPUParticles3D

@onready var slab: MeshInstance3D = $Slab
@onready var top: MeshInstance3D = $Top
@onready var collision: CollisionShape3D = $Collision

func _ready() -> void:
	add_to_group("ambush_grave")
	var ps: Array = get_tree().get_nodes_in_group("player")
	if ps.size() > 0:
		_player = ps[0]
	_dirt = CPUParticles3D.new()
	_dirt.amount = 16
	_dirt.lifetime = 0.55
	_dirt.one_shot = true
	_dirt.explosiveness = 0.9
	_dirt.emitting = false
	_dirt.direction = Vector3(0, 1, 0)
	_dirt.spread = 38.0
	_dirt.initial_velocity_min = 2.0
	_dirt.initial_velocity_max = 4.2
	_dirt.gravity = Vector3(0, -9.8, 0)
	_dirt.scale_amount_min = 0.05
	_dirt.scale_amount_max = 0.11
	var dm := StandardMaterial3D.new()
	dm.albedo_color = Color(0.4, 0.3, 0.18)
	_dirt.mesh = BoxMesh.new()
	_dirt.mesh.material = dm
	add_child(_dirt)
	_dirt.position = Vector3(0, 0.25, 0)

func _physics_process(delta: float) -> void:
	if _state == 2:
		return
	if _state == 0:
		if _player and is_instance_valid(_player) \
				and global_position.distance_to(_player.global_position) <= trigger_radius:
			_state = 1
			_t = 0.0
			_dirt.restart()
		return
	# Rumbling: the stone shudders in its socket for 0.35 s.
	_t += delta
	var shake: float = 0.035 * sin(_t * 72.0)
	slab.position.x = shake
	top.position.x = shake * 1.4
	if _t >= 0.35:
		_spring()

func _spring() -> void:
	_state = 2
	sprung = true
	slab.position.x = 0.0
	top.position.x = 0.0
	rotation.z = 0.38  # the stone tips as the grave cracks open
	collision.disabled = true
	_dirt.restart()
	var skel: Node3D = SkeletonScene.instantiate()
	get_parent().add_child(skel)
	skel.global_position = global_position + Vector3(0, 0.3, 0)
	enemy = skel
	spawned.emit(skel)
	get_tree().call_group("combat_vfx", "hook_enemy", skel)
	get_tree().call_group("audio_manager", "hook_enemy", skel)
