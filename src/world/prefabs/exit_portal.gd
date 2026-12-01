class_name ExitPortal
extends Area3D
signal portal_entered
## The Exit Portal behind the Bell-Tower Warden. Dormant and dim until
## the Warden — Stage 1's Elite Gatekeeper — falls; then it flares
## violet-gold, and a player walking in ends the stage.

var active: bool = false
var _prompt_on: bool = false

@onready var disc: MeshInstance3D = $Disc
@onready var glow: OmniLight3D = $Glow

func _ready() -> void:
	body_entered.connect(_on_body_entered)
	_set_visuals()

func activate() -> void:
	if active:
		return
	active = true
	if _prompt_on:
		_prompt_on = false
		_set_prompt(false)
	_set_visuals()

## Teaching, same pattern as the sealed gate and the buried
## chests: the portal's rule (the Warden's death wakes it)
## was invisible — Kazuo stood at the goal on 2026-12-01
## and the game "didn't end", with nothing saying why.
## Stand near the dormant portal and the HUD names the
## gatekeeper.
func _physics_process(_delta: float) -> void:
	var near: bool = false
	if not active:
		var ps: Array = get_tree().get_nodes_in_group("player")
		if ps.size() > 0:
			var d: Vector3 = (ps[0] as Node3D).global_position \
					- global_position
			near = Vector2(d.x, d.z).length() < 4.5 \
					and absf(d.y) < 2.5
	if near == _prompt_on:
		return
	_prompt_on = near
	_set_prompt(near)

func _set_prompt(on: bool) -> void:
	var hud = get_tree().get_first_node_in_group("hud")
	if hud and hud.has_method("set_interact_prompt"):
		hud.set_interact_prompt(
			"EXIT PORTAL — DORMANT · THE BELL TOWER WARDEN GUARDS ITS FLAME"
			if on else "")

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
