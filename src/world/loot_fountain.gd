class_name LootFountain
extends RefCounted
## Shared physical loot fountain: bursts bouncing LootOrbs out of a
## source node as SIBLINGS (so the orbs survive the source shattering
## or the chest finishing its pop animation). Accounting stays instant
## in the caller — orbs are the celebratory physical layer, matching
## LootOrb's visual-only contract. Returns the orb count spawned.

static func burst(source: Node, n_gold: int, n_spirit: int) -> int:
	if source == null or not source.is_inside_tree():
		return 0
	var host: Node = source.get_parent()
	if host == null:
		return 0
	var players: Array = source.get_tree().get_nodes_in_group("player")
	if players.is_empty():
		return 0
	var player: Node = players[0]
	var pos: Vector3 = (source as Node3D).global_position if source is Node3D else Vector3.ZERO
	var ground_y: float = pos.y
	var spawned: int = 0
	for i in n_gold:
		var orb := LootOrb.new()
		host.add_child(orb)
		orb.setup("gold", pos, ground_y, player)
		spawned += 1
	for i in n_spirit:
		var orb2 := LootOrb.new()
		host.add_child(orb2)
		orb2.setup("spirit", pos, ground_y, player)
		spawned += 1
	return spawned
