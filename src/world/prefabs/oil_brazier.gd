class_name OilBrazier
extends StaticBody3D
## Explosive oil brazier: any solid hit detonates it once — 40 heavy to
## enemies in 3.5 m, chain-detonates braziers and shatters graves in
## 3.5 m, and splashes the player for a tier inside 2.2 m. Bait, don't hug.

signal shattered

var exploded: bool = false

func _ready() -> void:
	add_to_group("breakable")
	# Phase C: an ignited shield disc finds oil braziers by
	# this group and detonates them by proximity alone.
	add_to_group("oil_brazier")

func take_hit(damage: int, _attacker_pos: Vector3, _opts: Dictionary = {}) -> bool:
	if exploded or damage <= 0:
		return false
	exploded = true
	shattered.emit()
	var ps: Array = get_tree().get_nodes_in_group("player")
	var pl = ps[0] if ps.size() > 0 else null
	for e in get_tree().get_nodes_in_group("enemies"):
		if global_position.distance_to(e.global_position) <= 3.5:
			if e.take_hit(40, global_position, {"heavy": true}) and pl:
				PlayerCombat.reward_kill(pl, e)
	for b in get_tree().get_nodes_in_group("breakable"):
		if b == self:
			continue
		if global_position.distance_to(b.global_position) <= 3.5:
			b.take_hit(20, global_position, {"heavy": true})
	if pl and global_position.distance_to(pl.global_position) <= 2.2:
		pl.take_damage(1, global_position)
	_spawn_blast(pl)
	queue_free()
	return false

func _spawn_blast(pl) -> void:
	var parent: Node = get_parent()
	if parent:
		var ring := GoldShockwaveRing.new()
		ring.color = Color(1.0, 0.55, 0.15)
		ring.radius_max = 3.5
		ring.duration = 0.35
		parent.add_child(ring)
		ring.global_position = global_position + Vector3(0, 0.4, 0)
	get_tree().call_group("audio_manager", "play", "warden_slam")
	if pl and pl.rig and global_position.distance_to(pl.global_position) <= 8.0:
		pl.rig.add_shake(0.55)
