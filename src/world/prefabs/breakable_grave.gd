extends StaticBody3D
signal shattered
## Breakable gravestone (GDD: plunge/sword shatters graves for secrets).
## Single take_hit entry point; rewards credit the attacking player.

## Relic graves hide an armor upgrade: shattering one raises the player's
## armor one tier. Marked in the stage scene; gold trim makes them spottable.
@export var grants_armor_upgrade: bool = false

var hp: int = 20
var spirit_value: int = 3
var gold_value: int = 8
var broken: bool = false

func _ready() -> void:
	add_to_group("breakable")
	if grants_armor_upgrade:
		_apply_relic_tint()
		var glow := OmniLight3D.new()
		glow.light_color = Color(1.0, 0.8, 0.35)
		glow.light_energy = 1.2
		glow.omni_range = 4.5
		glow.position = Vector3(0, 1.2, 0)
		add_child(glow)

## Subtle gold trim: the cap stone goes gold with a soft glow, the slab warms.
func _apply_relic_tint() -> void:
	var top: MeshInstance3D = get_node_or_null("Top")
	if top and top.material_override:
		var m: StandardMaterial3D = top.material_override.duplicate()
		m.albedo_color = Color(0.85, 0.68, 0.3)
		m.emission_enabled = true
		m.emission = Color(0.9, 0.65, 0.2)
		m.emission_energy_multiplier = 0.6
		top.material_override = m
	var slab: MeshInstance3D = get_node_or_null("Slab")
	if slab and slab.material_override:
		var m2: StandardMaterial3D = slab.material_override.duplicate()
		m2.albedo_color = Color(0.66, 0.6, 0.48)
		slab.material_override = m2

func take_hit(damage: int, attacker_pos: Vector3, opts: Dictionary = {}) -> bool:
	if broken or damage <= 0:
		return false
	hp -= damage
	if hp > 0:
		scale = Vector3.ONE * 0.92
		return false
	broken = true
	shattered.emit()
	var ps: Array = get_tree().get_nodes_in_group("player")
	if ps.size() > 0:
		ps[0].add_spirits(spirit_value)
		ps[0].add_gold(gold_value)
		if grants_armor_upgrade:
			ps[0].upgrade_armor()
	queue_free()
	return true
