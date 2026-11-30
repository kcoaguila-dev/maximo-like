class_name BuriedChest
extends StaticBody3D
signal secret_found
## A Maximo-style buried chest: a cracked rune seal flush with the
## flagstones. ONLY a downward plunge opens it — sword swings and the
## thrown shield do nothing. On open, a golden chest pops out of the
## floor and pays gold + spirits to the player. Groups: "secret"
## (scorecard counting) and "breakable" (hit queries).

@export var gold_value: int = 30
@export var spirit_value: int = 12
## Relic chests: a non-empty relic_id turns this chest into a
## Maximo-style power spike (flameblade / storm_boomerang /
## quake_plunge) on top of the usual gold + spirits.
@export var relic_id: String = ""
## The hidden alcove 1-UP: grants +1 life (capped by tuning).
@export var grants_extra_life: bool = false

var opened: bool = false
var pop: float = 0.0

@onready var seal_mesh: MeshInstance3D = $Seal
@onready var chest_node: Node3D = $Chest

func _ready() -> void:
	add_to_group("breakable")
	add_to_group("secret")
	chest_node.visible = false
	chest_node.position.y = -0.55

func take_hit(damage: int, attacker_pos: Vector3, opts: Dictionary = {}) -> bool:
	if opened or damage <= 0:
		return false
	if not bool(opts.get("plunge", false)):
		return false
	opened = true
	seal_mesh.visible = false
	chest_node.visible = true
	# Celebratory physical fountain: bouncing LootOrbs burst from the
	# chest itself (counts from tuning), not just a silent increment.
	var cfg: TuningConfig = load("res://config/tuning.tres")
	LootFountain.burst(self, cfg.chest_gold_orbs, cfg.chest_spirit_orbs)
	var ps: Array = get_tree().get_nodes_in_group("player")
	if ps.size() > 0:
		ps[0].add_gold(gold_value)
		ps[0].add_spirits(spirit_value)
		if relic_id != "":
			ps[0].grant_relic(relic_id)
		if grants_extra_life:
			ps[0].add_life()
	secret_found.emit()
	return true

func _physics_process(delta: float) -> void:
	if opened and pop < 1.0:
		pop = minf(pop + delta * 2.5, 1.0)
		chest_node.position.y = -0.55 + 0.55 * pop
