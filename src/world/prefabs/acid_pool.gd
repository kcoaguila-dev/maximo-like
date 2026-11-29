extends Area3D
## Swamp acid: damages and throws the player back to their checkpoint
## (fair stakes: a hazard costs a tier, never progress-wiping).

func _ready() -> void:
	body_entered.connect(_on_body)

func _on_body(body: Node) -> void:
	if not body.is_in_group("player"):
		return
	# No invulnerable mode exists anymore (pivot): acid always bites.
	body.take_damage(1, global_position)
	if not body.armor.is_dead():
		body.global_position = body.checkpoint_position
		body.velocity = Vector3.ZERO
