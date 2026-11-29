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
	# Respawn on the shrine's approach side, centered on the path (z=0):
	# the old +2z offset put respawns on the south wall edge — a trap for
	# the shrine right before the narrow gauntlet ledges.
	body.set_checkpoint(global_position + Vector3(-1.0, 0.2, -3.0))
	body.repair_shield()
	body.bank_gold()
	if not activated:
		# Armor restore is a one-time discovery gift per shrine — later
		# touches still checkpoint/repair/bank, but can't farm armor.
		activated = true
		body.restore_armor()
		var m: StandardMaterial3D = crystal.material_override
		m.emission_enabled = true
