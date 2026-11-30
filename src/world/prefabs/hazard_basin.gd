extends Area3D
## The swamp basin under the whole stage: a missed jump splashes into
## a visible, readable lethal hazard ~3.5 m down instead of tumbling
## through empty black space. Death is the standard flow — the gold
## grave lands on the last safe ground, respawn at the checkpoint.
## The y < -20 check in the player controller stays as a failsafe.

func _ready() -> void:
	body_entered.connect(_on_body)

func _on_body(body: Node) -> void:
	if body.is_in_group("player"):
		PlayerCombat.die(body)
