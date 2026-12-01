class_name BuriedChest
extends StaticBody3D

## Cached once, loaded lazily at runtime (same compile-order
## quirk as EnemyBase - a const preload of tuning.tres here
## breaks static references to this class's chain).
static var _tuning_cache: TuningConfig = null
static func tuning_cfg() -> TuningConfig:
	if _tuning_cache == null:
		_tuning_cache = load("res://config/tuning.tres")
	return _tuning_cache
signal secret_found
## A Maximo-style buried chest: a stone ring with a gold
## medallion at its heart, flush with the flagstones — the old
## plain dark disc read as a dirt patch, not treasure (Kazuo,
## 2026-12-01). ONLY a downward plunge opens it — sword swings and the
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
@onready var coin_mesh: MeshInstance3D = $Seal/SealCoin
@onready var chest_node: Node3D = $Chest

var _seal_mat: StandardMaterial3D = null
var _prompt_on: bool = false
var _refusing: bool = false

func _ready() -> void:
	add_to_group("breakable")
	add_to_group("secret")
	add_to_group("buried_chest")
	chest_node.visible = false
	chest_node.position.y = -0.55
	# Per-instance copy so the gold medallion can breathe a
	# soft amber pulse (the shared tscn material would pulse
	# every chest in the stage in lockstep).
	if coin_mesh.material_override is StandardMaterial3D:
		_seal_mat = (coin_mesh.material_override as StandardMaterial3D).duplicate() as StandardMaterial3D
		coin_mesh.material_override = _seal_mat

func _process(_delta: float) -> void:
	if _seal_mat != null and not opened:
		var t: float = Time.get_ticks_msec() / 1000.0 + global_position.x * 0.7
		_seal_mat.emission_energy_multiplier = 0.38 + 0.17 * (0.5 + 0.5 * sin(t * 2.0))

func take_hit(damage: int, attacker_pos: Vector3, opts: Dictionary = {}) -> bool:
	if opened or damage <= 0:
		return false
	if not bool(opts.get("plunge", false)):
		_refuse()
		return false
	opened = true
	seal_mesh.visible = false
	chest_node.visible = true
	# Celebratory physical fountain: bouncing LootOrbs burst from the
	# chest itself (counts from tuning), not just a silent increment.
	LootFountain.burst(self, tuning_cfg().chest_gold_orbs, tuning_cfg().chest_spirit_orbs)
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

## A wrong-move hit must SAY so: dull clang + the seal shudders.
## Silent refusal taught Kazuo the chest "does nothing".
func _refuse() -> void:
	if _refusing or not is_inside_tree():
		return
	_refusing = true
	var am = get_tree().get_first_node_in_group("audio_manager")
	if am and am.has_method("play"):
		am.play("shield_clang", 0.5)
	var tw := create_tween()
	tw.tween_property(seal_mesh, "scale", Vector3(1.1, 1.0, 1.1), 0.06)
	tw.tween_property(seal_mesh, "scale", Vector3.ONE, 0.12)
	tw.tween_callback(func() -> void: _refusing = false)

func _physics_process(delta: float) -> void:
	_update_prompt()
	if opened and pop < 1.0:
		pop = minf(pop + delta * 2.5, 1.0)
		chest_node.position.y = -0.55 + 0.55 * pop

## Teaching, same pattern as the sealed gate: stand ON a buried
## chest and the HUD prompt names the move it wants. A buried
## chest is a secret (Kazuo, 2026-12-01): the old 4 m sphere
## announced it from the next room and through the floor above
## the trap pit. The prompt now confirms a find — within 1.9 m
## horizontally and on the same level (|dy| < 1.1) — the faint
## cracked seal on the ground stays the discovery tell.
func _update_prompt() -> void:
	var near: bool = false
	if not opened:
		var ps: Array = get_tree().get_nodes_in_group("player")
		if ps.size() > 0:
			var d: Vector3 = (ps[0] as Node3D).global_position - global_position
			near = Vector2(d.x, d.z).length() < 1.9 and absf(d.y) < 1.1
	if near == _prompt_on:
		return
	_prompt_on = near
	var hud = get_tree().get_first_node_in_group("hud")
	if hud and hud.has_method("set_interact_prompt"):
		hud.set_interact_prompt("BURIED CHEST - PLUNGE FROM ABOVE TO CRACK THE SEAL" if near else "")
