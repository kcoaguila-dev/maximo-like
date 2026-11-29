extends Area3D
## Reclaimable grave marker: holds gold dropped on death (GDD fair stakes).

var amount: int = 0

func _ready() -> void:
	add_to_group("gold_grave")
	body_entered.connect(_on_body)

func _on_body(body: Node) -> void:
	if body.is_in_group("player") and amount > 0:
		body.add_gold(amount)
		amount = 0
		queue_free()
