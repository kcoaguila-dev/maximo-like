class_name SecretWall
extends StaticBody3D
## A cracked false wall: light hits thud off it; only heavy, plunge,
## boomerang or explosion force shatters it open.

signal shattered

var broken: bool = false

func _ready() -> void:
	add_to_group("breakable")

func take_hit(damage: int, _attacker_pos: Vector3, opts: Dictionary = {}) -> bool:
	if broken or damage <= 0:
		return false
	if not bool(opts.get("heavy", false)) and not bool(opts.get("plunge", false)):
		return false
	broken = true
	shattered.emit()
	queue_free()
	return false
