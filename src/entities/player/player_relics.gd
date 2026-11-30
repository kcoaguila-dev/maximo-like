class_name PlayerRelics
extends RefCounted
## Relic effect helpers (implementation behind PlayerController's
## delegators, mirroring PlayerGold). All numbers come from tuning;
## ownership lives in the pure RelicState on the player.

## Melee / heavy-chop damage multiplier: 1.5x with the Flameblade,
## 1.0 otherwise. Applied by PlayerCombat's swing and chop paths.
static func flame_mult(p) -> float:
	if p.relics != null and p.relics.has(RelicState.FLAMEBLADE):
		return p.cfg.relic_flameblade_mult
	return 1.0

static func apply_flame(p, damage: int) -> int:
	return int(round(float(damage) * flame_mult(p)))

## Quake Plunge shockwave: on a plunge landing (ground or bounce),
## a wide ground ring damages and launches every enemy in radius
## and shatters breakables — in ANY armor tier, unlike the Gold
## Sunfire ring it stacks with. The direct plunge target (skip)
## is never double-hit.
static func quake_shockwave(p, skip: Node) -> void:
	if p.relics == null or not p.relics.has(RelicState.QUAKE_PLUNGE):
		return
	var r: float = p.cfg.relic_quake_radius
	var dmg: int = p.cfg.relic_quake_damage
	var center2 := Vector2(p.global_position.x, p.global_position.z)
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
			b.take_hit(dmg, p.global_position, {"heavy": true, "plunge": false})
	var ring := GoldShockwaveRing.new()
	ring.color = Color(0.90, 0.55, 0.20)
	ring.radius_max = r
	ring.duration = 0.4
	p.get_parent().add_child(ring)
	ring.global_position = p.global_position + Vector3(0, 0.25, 0)
	p.quake_performed.emit(p.global_position)
