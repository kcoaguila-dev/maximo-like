extends Area3D
## Reclaimable grave marker: holds gold dropped on death (GDD fair stakes).

var amount: int = 0

func _ready() -> void:
	add_to_group("gold_grave")
	body_entered.connect(_on_body)
	# The marker keeps the old box's emissive gold — now worn by
	# a real gravestone silhouette instead of a gold brick.
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(1, 0.85, 0.2)
	m.emission_enabled = true
	m.emission = Color(1, 0.8, 0.2)
	_tint($Mesh, m)

func _tint(n: Node, m: Material) -> void:
	if n is MeshInstance3D:
		(n as MeshInstance3D).material_override = m
	for c in n.get_children():
		_tint(c, m)

func _on_body(body: Node) -> void:
	if body.is_in_group("player") and amount > 0:
		body.add_gold(amount)
		amount = 0
		queue_free()
