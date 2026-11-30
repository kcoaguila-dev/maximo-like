class_name PlungeState
extends RefCounted
## Downward sword plunge: fast fall, bounce off enemies (Grim +bounce),
## shatter breakables below, short recovery on plain ground.
## Phase B magnetism: while falling, the plunge steers toward the
## nearest valid target below (enemy, unopened buried chest, or
## plunge-only bell) inside cfg.plunge_magnet_radius, so a plunge
## aimed "close enough" still lands on the thing it was aimed at.

var landed_timer: float = -1.0

func enter(p) -> void:
	landed_timer = -1.0
	p.attack_buffered = false
	p.velocity.x *= 0.2
	p.velocity.z *= 0.2

## Nearest magnet target below the player, or null. Enemies come
## from the "enemies" group, chests from "secret" (unopened only),
## plunge bells from "switch" (requires_plunge, un-rung only).
func _magnet_target(p) -> Node3D:
	var best: Node3D = null
	var best_d: float = p.cfg.plunge_magnet_radius
	for e in p.get_tree().get_nodes_in_group("enemies"):
		if e.get("dead") == true:
			continue
		var d: float = _consider(p, e, best_d)
		if d >= 0.0:
			best_d = d
			best = e
	for c in p.get_tree().get_nodes_in_group("secret"):
		# BuriedChests only; duck-typed so this state never drags
		# the world prefab classes into the player's preload chain.
		if c.get("opened") == null or bool(c.get("opened")):
			continue
		var d2: float = _consider(p, c, best_d)
		if d2 >= 0.0:
			best_d = d2
			best = c
	for s in p.get_tree().get_nodes_in_group("switch"):
		if s.get("requires_plunge") != true or s.get("has_rung") != false:
			continue
		var d3: float = _consider(p, s, best_d)
		if d3 >= 0.0:
			best_d = d3
			best = s
	return best

## Horizontal distance when the candidate is below the player and
## inside the current best radius, else -1.
func _consider(p, node: Node3D, best_d: float) -> float:
	if node.global_position.y >= p.global_position.y:
		return -1.0
	var d: float = Vector2(node.global_position.x - p.global_position.x,
			node.global_position.z - p.global_position.z).length()
	return d if d <= best_d else -1.0

func physics_update(p, delta: float) -> String:
	if landed_timer >= 0.0:
		landed_timer += delta
		p.apply_horizontal(delta, 0.2)
		if landed_timer > 0.15:
			return "locomotion"
		return ""
	p.velocity.y = -p.cfg.plunge_fall_speed
	var target: Node3D = _magnet_target(p)
	if target != null:
		var steer: Vector3 = MovementMath.plunge_magnet_velocity(
				p.global_position, target.global_position,
				p.cfg.plunge_magnet_speed, delta)
		p.velocity.x = steer.x
		p.velocity.z = steer.z
	if p.plunge_strike():
		return "aerial"
	if p.is_on_floor():
		landed_timer = 0.0
		p.gold_shockwave(null)  # Gold Armor: landing burst (no-op below Gold)
		p.quake_shockwave(null)  # Quake Plunge relic: any-tier landing burst
	return ""
