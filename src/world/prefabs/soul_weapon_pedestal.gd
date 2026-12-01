class_name SoulWeaponPedestal
extends Node3D

## Cached once, loaded lazily at runtime (same compile-order
## quirk as EnemyBase — a const preload of tuning.tres here
## breaks static references to this class's chain).
static var _tuning_cache: TuningConfig = null
static func tuning_cfg() -> TuningConfig:
	if _tuning_cache == null:
		_tuning_cache = load("res://config/tuning.tres")
	return _tuning_cache

signal secret_found
signal revealed
## The Hidden Soul Vault (Part 2): a stone plinth on the
## terrace that stays dormant — bare stone, no sword — until
## BOTH terrace bells have rung (stage_01.gd does the wiring
## and calls reveal()). Then the Soul Greatsword manifests,
## hovering and turning over the plinth in spectral cyan.
## The knight who walks up to it claims the blade into the
## Arsenal — unlocked AND equipped, permanently, across
## stages — and the vault counts as one of the stage's
## secrets (group "secret", secret_found, like a chest).

var is_revealed: bool = false
var claimed: bool = false
var _sword: Node3D = null
var _glow: OmniLight3D = null
var _base_y: float = 0.0
var _t: float = 0.0

func _ready() -> void:
	add_to_group("secret")
	_sword = get_node_or_null("Sword")
	_glow = get_node_or_null("Glow")
	if _sword != null:
		_sword.visible = false
		_base_y = _sword.position.y
		_dress_sword()
	if _glow != null:
		_glow.visible = false

## Spectral cyan-amber soul fire on the blade, mirroring the
## drawn Greatsword's treatment in hero_anim (Part 1).
func _dress_sword() -> void:
	for mi in _sword.find_children("*", "MeshInstance3D", true, false):
		var active: Material = mi.get_active_material(0)
		if active is BaseMaterial3D:
			var m := (active as BaseMaterial3D).duplicate() as StandardMaterial3D
			if m != null:
				m.emission_enabled = true
				m.emission = Color(0.55, 0.90, 1.0)
				m.emission_energy_multiplier = 1.1
				mi.material_override = m

func reveal() -> void:
	if is_revealed or claimed:
		return
	is_revealed = true
	if _sword != null:
		_sword.visible = true
	if _glow != null:
		_glow.visible = true
	revealed.emit()
	var am = get_tree().get_first_node_in_group("audio_manager")
	if am and am.has_method("play"):
		am.play("bell_chime", 0.8)

func _process(delta: float) -> void:
	if is_revealed and not claimed and _sword != null:
		_t += delta
		_sword.rotation.y += delta * 0.9
		_sword.position.y = _base_y + sin(_t * 1.8) * 0.07

func _physics_process(_delta: float) -> void:
	if not is_revealed or claimed:
		return
	var ps: Array = get_tree().get_nodes_in_group("player")
	if ps.is_empty():
		return
	if global_position.distance_to((ps[0] as Node3D).global_position) \
			<= tuning_cfg().pedestal_claim_radius:
		_claim(ps[0])

func _claim(p) -> void:
	claimed = true
	if p.arsenal != null:
		p.arsenal.unlock(ArsenalState.SOUL_GREATSWORD)
		p.arsenal.equip(ArsenalState.SOUL_GREATSWORD)
		p.arsenal.save_game()
	if _sword != null:
		_sword.visible = false
	if _glow != null:
		_glow.visible = false
	var hud = get_tree().get_first_node_in_group("hud")
	if hud and hud.has_method("show_banner"):
		hud.show_banner("SOUL GREATSWORD CLAIMED", "CARRIES ACROSS STAGES")
	var am = get_tree().get_first_node_in_group("audio_manager")
	if am and am.has_method("play"):
		am.play("bell_chime", 0.7)
	secret_found.emit()
