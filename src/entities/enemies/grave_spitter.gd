class_name GraveSpitter
extends EnemyBase
## Stationary skull turret: lobs arcing projectiles at the player.

const ProjectileScene := preload("res://src/entities/enemies/spitter_projectile.tscn")
## enemy_anim.gd plays the cast clip on this signal.
signal spat
var shoot_cooldown: float = 1.5

func _init() -> void:
	hp_max = 20
	move_speed = 0.0
	attack_range = 0.0
	aggro_range = 15.0
	spirit_value = 3
	gold_value = 6

func _physics_process(delta: float) -> void:
	if dead:
		return
	velocity.y -= 22.0 * delta
	move_and_slide()
	if stagger > 0.0:
		stagger -= delta
		return
	if player == null or not is_instance_valid(player):
		var ps: Array = get_tree().get_nodes_in_group("player")
		if ps.size() > 0:
			player = ps[0]
		return
	shoot_cooldown -= delta
	var dist: float = global_position.distance_to(player.global_position)
	if dist <= aggro_range and shoot_cooldown <= 0.0:
		shoot_cooldown = 2.6
		spat.emit()
		var ball = ProjectileScene.instantiate()
		get_parent().add_child(ball)
		ball.launch(global_position + Vector3(0, 1.6, 0), player.global_position + Vector3(0, 0.8, 0), 1.15, 22.0)
