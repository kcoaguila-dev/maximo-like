extends StaticBody3D
## Breakable gravestone (GDD: plunge/sword shatters graves for secrets).
## Single take_hit entry point; rewards credit the attacking player.

var hp: int = 20
var spirit_value: int = 3
var gold_value: int = 8
var broken: bool = false

func _ready() -> void:
	add_to_group("breakable")

func take_hit(damage: int, attacker_pos: Vector3) -> bool:
	if broken or damage <= 0:
		return false
	hp -= damage
	if hp > 0:
		scale = Vector3.ONE * 0.92
		return false
	broken = true
	var ps: Array = get_tree().get_nodes_in_group("player")
	if ps.size() > 0:
		ps[0].add_spirits(spirit_value)
		ps[0].add_gold(gold_value)
	queue_free()
	return true
