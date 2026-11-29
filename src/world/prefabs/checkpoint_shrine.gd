extends Area3D
## Free checkpoint shrine (GDD: saves never cost anything): sets respawn,
## repairs a broken shield, and banks unbanked gold.

var activated: bool = false
@onready var crystal: MeshInstance3D = $Crystal

func _ready() -> void:
	body_entered.connect(_on_body)

func _on_body(body: Node) -> void:
	if not body.is_in_group("player"):
		return
	body.set_checkpoint(global_position + Vector3(0, 0.2, 2.0))
	body.repair_shield()
	body.bank_gold()
	if not activated:
		activated = true
		var m: StandardMaterial3D = crystal.material_override
		m.emission_enabled = true
