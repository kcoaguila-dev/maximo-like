class_name PlayerGold
extends RefCounted
## Gold Armor perks that resolve around the player (Sunfire Plunge),
## split out of player_combat.gd for the CONTROL_DOC file-size cap.

## Gold Armor Sunfire Plunge: radial golden burst around the player.
## Heavy damage to every enemy in radius except `skip` (the plunge's
## direct target, already hit this frame), damages breakables, and spawns
## the expanding ring visual. No-op below Gold tier.
static func gold_shockwave(p, skip: Node) -> void:
	if p.armor.tier != ArmorState.Tier.GOLD:
		return
	var r: float = p.cfg.gold_plunge_shockwave_radius
	var dmg: int = p.cfg.gold_plunge_shockwave_damage
	# Radius is measured on the ground plane: the burst travels along the
	# floor (like the Warden's ring), so a plunge connecting from height
	# still washes over everything within the ring.
	var center2: Vector2 = Vector2(p.global_position.x, p.global_position.z)
	for e in p.get_tree().get_nodes_in_group("enemies"):
		if e == skip:
			continue
		if center2.distance_to(Vector2(e.global_position.x, e.global_position.z)) <= r:
			if e.take_hit(dmg, p.global_position, {"heavy": true, "plunge": false}):
				PlayerCombat.reward_kill(p, e)
	for b in p.get_tree().get_nodes_in_group("breakable"):
		if b == skip:
			continue
		if center2.distance_to(Vector2(b.global_position.x, b.global_position.z)) <= r:
			b.take_hit(dmg, p.global_position)
	var ring := GoldShockwaveRing.new()
	ring.radius_max = r
	p.get_parent().add_child(ring)
	ring.global_position = p.global_position + Vector3(0, 0.25, 0)

## Returns
