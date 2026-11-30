extends Area3D
## Free checkpoint shrine (GDD: saves never cost anything): sets respawn,
## repairs a broken shield, and banks unbanked gold.

var activated: bool = false
@onready var crystal: MeshInstance3D = $Crystal

const _CYAN := Color(0.45, 0.95, 1.0)
const _GOLD := Color(1.0, 0.78, 0.3)
var _flash: float = 0.0

func _ready() -> void:
	body_entered.connect(_on_body)

## Visual only: the crystal slowly rotates and bobs; a bank flashes
## it warm gold, then it settles back to active cyan (or dull).
func _process(delta: float) -> void:
	crystal.rotation.y += delta * 0.9
	crystal.position.y = 2.62 + sin(Time.get_ticks_msec() * 0.0016) * 0.05
	if _flash > 0.0:
		_flash -= delta
		if _flash <= 0.0:
			var m: StandardMaterial3D = crystal.material_override
			m.emission = _CYAN
			m.emission_enabled = activated

func _on_body(body: Node) -> void:
	if not body.is_in_group("player"):
		return
	# Respawn on the shrine's approach side, centered on the path (z=0):
	# the old +2z offset put respawns on the south wall edge — a trap for
	# the shrine right before the narrow gauntlet ledges.
	body.set_checkpoint(global_position + Vector3(-1.0, 0.2, -3.0))
	body.repair_shield()
	body.bank_gold()
	var fm: StandardMaterial3D = crystal.material_override
	fm.emission_enabled = true
	fm.emission = _GOLD
	_flash = 1.2
	if not activated:
		# Armor restore is a one-time discovery gift per shrine — later
		# touches still checkpoint/repair/bank, but can't farm armor.
		activated = true
		body.restore_armor()
		var m: StandardMaterial3D = crystal.material_override
		m.emission_enabled = true
