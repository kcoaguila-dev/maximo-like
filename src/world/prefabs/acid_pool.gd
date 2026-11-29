extends Area3D
## Swamp acid: damages and throws the player back to their checkpoint
## (fair stakes: a hazard costs a tier, never progress-wiping).

func _ready() -> void:
	body_entered.connect(_on_body)

func _on_body(body: Node) -> void:
	if body.is_in_group("enemies"):
		# Environmental kill: acid melts non-boss enemies instantly, and
		# the player is credited — a heavy launch into acid is a tactic.
		if not body.has_signal("boss_died") and not body.dead:
			if body.take_hit(999, global_position, {"heavy": true}):
				var ps: Array = get_tree().get_nodes_in_group("player")
				if ps.size() > 0:
					PlayerCombat.reward_kill(ps[0], body)
		return
	if not body.is_in_group("player"):
		return
	# No invulnerable mode exists anymore (pivot): acid always bites.
	body.take_damage(1, global_position)
	if not body.armor.is_dead():
		body.global_position = body.checkpoint_position
		body.velocity = Vector3.ZERO
