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
	# Dual-sided hitstop (Phase B): the freeze ticks here because
	# this override replaces the base process.
	if hitstop_left > 0.0:
		hitstop_left -= delta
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
	# A turret that never turns reads as a statue (Kazuo,
	# 2026-12-01: "an enemy standing there doing nothing").
	# Track the player with the same capped turn the melee
	# enemies use — intent stays visible even while the lob
	# arc is blocked by cover.
	if dist <= aggro_range * 1.4:
		var to_p: Vector3 = player.global_position \
				- global_position
		to_p.y = 0.0
		if to_p.length() > 0.05:
			_face_capped(to_p.normalized(), delta)
	if dist <= aggro_range and shoot_cooldown <= 0.0 and _has_los():
		shoot_cooldown = 2.6
		spat.emit()
		var ball = ProjectileScene.instantiate()
		get_parent().add_child(ball)
		var to: Vector3 = player.global_position + Vector3(0, 0.8, 0)
		ball.launch(global_position + Vector3(0, 1.6, 0), to,
				_flight_time(to), 22.0)

## The lob's flight time. Outdoors it is the designed 1.15 s
## high arc (the bog spitter lobs over the shore). Under a
## ceiling that arc is a statue-maker: its apex punches the
## roof slab, the flight-path check rightly refuses every
## shot, and the spitter never fires at all — the catacombs
## wave-2 spitter stood frozen mid-hall (probe-verified
## 2026-12-01: segment 2 of every arc hit RoofSlab1). With a
## ceiling within 4.5 m overhead, fly a flat 0.62 s arc
## instead: apex ~0.8 m over the launch point on flat ground,
## clear of the 9.25 slab underside from the hall floor.
func _flight_time(to: Vector3) -> float:
	var from: Vector3 = global_position + Vector3(0, 1.6, 0)
	var space := get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.create(
			from, from + Vector3(0, 4.5, 0))
	q.exclude = [get_rid()]
	return 0.62 if not space.intersect_ray(q).is_empty() else 1.15

## Flight-path check: a spitter only lobs when the orb's actual
## ballistic arc can reach the player. Without this the terrace
## spitter lobbed orbs through the catacombs roof at a player
## indoors (Kazuo, 2026-11-30 23:10). A straight line-of-sight
## ray is NOT enough - the bog spitter is designed to lob over
## the low shore, so the check walks the same parabola launch()
## will fly (8 segment rays) and stops at the first world hit.
func _has_los() -> bool:
	var from: Vector3 = global_position + Vector3(0, 1.6, 0)
	var to: Vector3 = player.global_position + Vector3(0, 0.8, 0)
	var ft: float = _flight_time(to)
	var disp: Vector3 = to - from
	var vel := Vector3(disp.x / ft, (disp.y + 0.5 * 22.0 * ft * ft) / ft, disp.z / ft)
	var space := get_world_3d().direct_space_state
	var prev: Vector3 = from
	var steps: int = 8
	for i in range(1, steps + 1):
		var t: float = ft * float(i) / float(steps)
		var pt: Vector3 = from + vel * t + Vector3(0, -11.0, 0) * t * t
		var q := PhysicsRayQueryParameters3D.create(prev, pt)
		q.exclude = [get_rid()]
		var hit: Dictionary = space.intersect_ray(q)
		if not hit.is_empty():
			if hit.get("collider") == player:
				return true
			# Final-segment graze at the target's feet (a slope
			# lip under a standing player) still counts as a
			# reachable lob; anything earlier is real cover.
			return i == steps and (hit["position"] as Vector3).distance_to(to) < 1.0
		prev = pt
	return true
