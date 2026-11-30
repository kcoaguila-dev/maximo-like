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
@onready var gold_label: Label = $ClearUI/Panel/VBox/Gold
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
	if player and player.has_signal("died"):
		player.died.connect(_on_player_died)
	$ClearUI/Panel/VBox/PlayAgain.pressed.connect(_on_play_again)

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

func _on_player_died() -> void:
	deaths += 1

func _on_boss_died() -> void:
	cleared = true
	var portal = get_node_or_null("ExitPortal")
	if portal:
		portal.activate()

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
	var gold_total: int = 0
	if player:
		gold_total = player.banked_gold + player.unbanked_gold
	gold_label.text = "GOLD BANKED: %d" % gold_total
	scorecard.visible = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

func _on_play_again() -> void:
	get_tree().reload_current_scene()
