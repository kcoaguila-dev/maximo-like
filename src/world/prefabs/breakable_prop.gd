class_name BreakableProp
extends StaticBody3D
signal shattered
## Tactile sandbox prop (wooden crate / clay urn / rotting coffin):
## ONE hit from sword, plunge, or shield throw shatters it — debris
## burst, pickup SFX, and a fountain of physical LootOrbs. Gold/spirit
## accounting is instant (values + orb counts from tuning.tres);
## the orbs are the physical celebration layer. Group: "breakable".

enum Variant { CRATE, URN, COFFIN }

@export var variant: Variant = Variant.CRATE

var broken: bool = false
var cfg: TuningConfig

@onready var mesh_node: MeshInstance3D = $Mesh

func _ready() -> void:
	add_to_group("breakable")
	cfg = load("res://config/tuning.tres")
	_apply_variant()

func _apply_variant() -> void:
	# Kit GLB visuals (Blender prop kit) per variant; the tinted box
	# stays as a hidden fallback if a GLB visual is missing.
	var visuals := {
		Variant.CRATE: get_node_or_null("VisualCrate"),
		Variant.URN: get_node_or_null("VisualUrn"),
		Variant.COFFIN: get_node_or_null("VisualCoffin"),
	}
	var any_glb := false
	for key in visuals:
		var v := visuals[key] as Node3D
		if v != null:
			any_glb = true
			v.visible = key == variant
	if mesh_node != null:
		mesh_node.visible = not any_glb
		var m := StandardMaterial3D.new()
		match variant:
			Variant.URN:
				m.albedo_color = Color(0.45, 0.3, 0.2)
			Variant.COFFIN:
				m.albedo_color = Color(0.23, 0.16, 0.11)
			_:
				m.albedo_color = Color(0.4, 0.29, 0.17)
		m.roughness = 0.95
		mesh_node.material_override = m

func take_hit(damage: int, attacker_pos: Vector3, opts: Dictionary = {}) -> bool:
	if broken or damage <= 0:
		return false
	broken = true
	shattered.emit()
	if cfg == null:
		cfg = load("res://config/tuning.tres")
	LootFountain.burst(self, cfg.breakable_gold_orbs, cfg.breakable_spirit_orbs)
	var ps: Array = get_tree().get_nodes_in_group("player")
	if ps.size() > 0:
		ps[0].add_gold(cfg.breakable_gold_value)
		ps[0].add_spirits(cfg.breakable_spirit_value)
	# SFX rides the signal: AudioManager plays "grave_break" for every
	# breakable's shattered signal (signals up, calls down).
	queue_free()
	return true
