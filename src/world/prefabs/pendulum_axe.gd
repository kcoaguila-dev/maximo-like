extends Node3D
## Pendulum axe hazard: swings on a sine; the blade area damages on contact.

@export var swing_speed: float = 1.6
@export var swing_angle: float = 0.9
var t: float = 0.0
@onready var pivot: Node3D = $Pivot

func _ready() -> void:
	$Pivot/Blade.body_entered.connect(_on_blade)

func _physics_process(delta: float) -> void:
	t += delta
	pivot.rotation.z = sin(t * swing_speed) * swing_angle

func _on_blade(body: Node) -> void:
	if body.is_in_group("player"):
		body.take_damage(1, global_position)
	elif body.is_in_group("enemies") and not body.has_signal("boss_died"):
		# Universal hazard: the blade does not care whose bones it meets.
		# Baiting an enemy into the sweep is a kill, credited to the player.
		if body.take_hit(999, $Pivot/Blade.global_position, {"heavy": true}):
			var ps: Array = get_tree().get_nodes_in_group("player")
			if ps.size() > 0:
				PlayerCombat.reward_kill(ps[0], body)
