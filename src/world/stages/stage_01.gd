extends Node3D
## Stage 1 root: tracks run stats (kills, secrets, deaths, time) from
## entity signals, frames the Warden as the Elite Gatekeeper — his
## death activates the Exit Portal — and shows the Mastery Scorecard
## (rank via the pure StageScore) when the player enters the portal.
## cleared is set on Warden kill OR portal entry.

var cleared: bool = false
var kills: int = 0
var total_enemies: int = 0
var secrets_found: int = 0
var total_secrets: int = 0
var deaths: int = 0
var elapsed: float = 0.0
var scorecard_shown: bool = false

@onready var scorecard: PanelContainer = $ClearUI/Panel
@onready var title_label: Label = $ClearUI/Panel/VBox/Title
@onready var time_label: Label = $ClearUI/Panel/VBox/Time
@onready var enemies_label: Label = $ClearUI/Panel/VBox/Enemies
@onready var secrets_label: Label = $ClearUI/Panel/VBox/Secrets
@onready var chests_label: Label = $ClearUI/Panel/VBox/Chests
@onready var gold_label: Label = $ClearUI/Panel/VBox/Gold
@onready var completion_label: Label = $ClearUI/Panel/VBox/Completion
@onready var player = $Player

func _ready() -> void:
	Ps2Materials.apply_to_stage(self)  # PS2 stone on every CSG floor/wall
	var warden = get_node_or_null("Warden")
	if warden and warden.has_signal("boss_died"):
		warden.boss_died.connect(_on_boss_died)
	var portal = get_node_or_null("ExitPortal")
	if portal:
		portal.portal_entered.connect(_on_portal_entered)
	var enemies: Array = get_tree().get_nodes_in_group("enemies")
	total_enemies = enemies.size()
	for e in enemies:
		if e.has_signal("died"):
			e.died.connect(_on_enemy_died)
	# Ambush Graves hide one skeleton each: they count toward the
	# Mastery total from the start, and their spawns join the kill feed.
	var ambushes: Array = get_tree().get_nodes_in_group("ambush_grave")
	total_enemies += ambushes.size()
	for g in ambushes:
		g.spawned.connect(_on_ambush_spawned)
	var secrets: Array = get_tree().get_nodes_in_group("secret")
	for lk in get_tree().get_nodes_in_group("ambush_lockdown"):
		total_enemies += lk.wave_total
		lk.spawned.connect(_on_ambush_spawned)
	total_secrets = secrets.size()
	for s in secrets:
		s.secret_found.connect(_on_secret_found)
	_link_vault.call_deferred()
	if player and player.has_signal("died"):
		player.died.connect(_on_player_died)
	$ClearUI/Panel/VBox/PlayAgain.pressed.connect(_on_play_again)
	_spawn_bog_mist()
	_batch_dressing.call_deferred()

## Static dressing merges into MultiMesh batches once the
## whole stage is ready (draw calls — static_mesh_batcher).
## Deferred so Ps2Materials and the web profile's range
## trim have already settled the props' final materials.
func _batch_dressing() -> void:
	StaticMeshBatcher.batch_stage(self)

## Emerald bog mist (Phase D): a handful of large horizontal
## soft quads layered over the Acid Bog (generator places the
## AcidBog disc at (-4, -1.25, -20), scale 1.58). Drift is
## shader-TIME driven (assets/bog_mist.gdshader) — no per-frame
## code, no allocation after this build. Built here, not in the
## generated .tscn.
func _spawn_bog_mist() -> void:
	var cfg: TuningConfig = load("res://config/tuning.tres")
	var mist_shader: Shader = load("res://assets/bog_mist.gdshader")
	var soft_tex: Texture2D = load("res://assets/textures/flame_soft.png")
	var mist := Node3D.new()
	mist.name = "BogMist"
	add_child(mist)
	var spots: Array = [
		[Vector3(-4, -0.1, -20), Vector2(15, 11)],
		[Vector3(-8, 0.5, -23), Vector2(11, 8)],
		[Vector3(0, 0.4, -17), Vector2(10, 8)],
		[Vector3(-5, 1.1, -19), Vector2(13, 9)],
		[Vector3(-10, 0.2, -16), Vector2(9, 7)],
		[Vector3(2, 0.9, -23), Vector2(9, 7)],
	]
	for i in mini(cfg.bog_mist_count, spots.size()):
		var q := MeshInstance3D.new()
		var quad := QuadMesh.new()
		quad.size = spots[i][1]
		q.mesh = quad
		var m := ShaderMaterial.new()
		m.shader = mist_shader
		m.set_shader_parameter("soft_tex", soft_tex)
		m.set_shader_parameter("seed", float(i) * 1.37 + 0.5)
		m.set_shader_parameter("alpha", 0.10 + 0.02 * float(i % 3))
		q.material_override = m
		q.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mist.add_child(q)
		q.global_position = spots[i][0]
		q.rotation_degrees = Vector3(-90, 0, float(i) * 23.0)

func _process(delta: float) -> void:
	if not scorecard_shown:
		elapsed += delta

func _on_enemy_died(_e) -> void:
	kills += 1

func _on_ambush_spawned(e) -> void:
	if e.has_signal("died"):
		e.died.connect(_on_enemy_died)
	# Lockdown-spawned enemies get the same VFX/audio wiring as
	# placed ones (loot fountains, hit cues) - grave ambushes
	# already had it via ambush_grave.gd, lockdown waves did not.
	get_tree().call_group("combat_vfx", "hook_enemy", e)
	get_tree().call_group("audio_manager", "hook_enemy", e)

func _on_secret_found() -> void:
	secrets_found += 1

## Soul vault (Part 2): the terrace bells no longer feed the
## gate — ringing BOTH reveals the Soul Greatsword pedestal
## east of the gate approach. Deferred like the gate's own
## switch linking, so every bell is grouped before we count.
var _vault_rung: int = 0

func _link_vault() -> void:
	if get_node_or_null("Zone4/SoulPedestal") == null:
		return
	for s in get_tree().get_nodes_in_group("switch"):
		if not s.rung.is_connected(_on_vault_switch_rung):
			s.rung.connect(_on_vault_switch_rung)

func _on_vault_switch_rung(_switch_node) -> void:
	_vault_rung += 1
	var total: int = get_tree().get_nodes_in_group("switch").size()
	if total > 0 and _vault_rung >= total:
		var pedestal = get_node_or_null("Zone4/SoulPedestal")
		if pedestal and pedestal.has_method("reveal"):
			pedestal.reveal()

func _on_player_died() -> void:
	deaths += 1

func _on_boss_died() -> void:
	cleared = true
	# The portal is NOT woken here any more: it self-gates on
	# its seal radius (Maximo rule, 2026-12-02) and flares open
	# when the arena is truly clear, Warden and guard alike.

func _on_portal_entered() -> void:
	cleared = true
	_show_scorecard()

func _show_scorecard() -> void:
	if scorecard_shown:
		return
	scorecard_shown = true
	var rank: String = StageScore.compute_rank(kills, total_enemies, secrets_found, total_secrets, deaths)
	title_label.text = "STAGE 1 CLEAR — RANK " + rank
	var secs: int = int(elapsed)
	time_label.text = "TIME: %02d:%02d" % [secs / 60, secs % 60]
	enemies_label.text = "ENEMIES: %d/%d" % [kills, total_enemies]
	secrets_label.text = "SECRETS: %d/%d" % [secrets_found, total_secrets]
	# Hidden chests discovered vs hidden (Kazuo, 2026-12-01):
	# buried chests are the stage's discovery stat, called out
	# separately from the wider secrets count.
	var chests: Array = get_tree().get_nodes_in_group("buried_chest")
	var chests_found: int = 0
	for c in chests:
		if c.opened:
			chests_found += 1
	chests_label.text = "HIDDEN CHESTS: %d/%d" % [chests_found, chests.size()]
	var gold_total: int = 0
	if player:
		gold_total = player.banked_gold + player.unbanked_gold
	gold_label.text = "GOLD BANKED: %d" % gold_total
	completion_label.text = "COMPLETION: %d%%" % StageScore.completion_percent(
			kills, total_enemies, secrets_found, total_secrets)
	scorecard.visible = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	# Stage clear STOPS the game (Kazuo, 2026-12-01): the world
	# freezes behind the scorecard instead of running on. The
	# panel (and its Play Again button) opts out of the pause;
	# Play Again releases it before reloading.
	scorecard.process_mode = Node.PROCESS_MODE_ALWAYS
	get_tree().paused = true

func _on_play_again() -> void:
	get_tree().paused = false
	get_tree().reload_current_scene()
