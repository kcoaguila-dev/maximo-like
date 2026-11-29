class_name ExitPortal
extends Area3D
signal portal_entered
## The Exit Portal behind the Bell-Tower Warden. Dormant and dim until
## the Warden — Stage 1's Elite Gatekeeper — falls; then it flares
## violet-gold, and a player walking in ends the stage.

var active: bool = false

@onready var disc: MeshInstance3D = $Disc
@onready var glow: OmniLight3D = $Glow

func _ready() -> void:
	body_entered.connect(_on_body_entered)
	_set_visuals()

func activate() -> void:
	if active:
		return
	active = true
	_set_visuals()

func _set_visuals() -> void:
	if disc and disc.material_override:
		var m: StandardMaterial3D = disc.material_override.duplicate()
		if active:
			m.albedo_color = Color(0.62, 0.4, 1.0, 0.9)
			m.emission = Color(0.55, 0.3, 1.0)
			m.emission_energy_multiplier = 2.2
		else:
			m.albedo_color = Color(0.3, 0.24, 0.45, 0.55)
			m.emission = Color(0.3, 0.2, 0.6)
			m.emission_energy_multiplier = 0.35
		disc.material_override = m
	if glow:
		glow.visible = active

func _on_body_entered(body: Node3D) -> void:
	if active and body.is_in_group("player"):
		portal_entered.emit()
