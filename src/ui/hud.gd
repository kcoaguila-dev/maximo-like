extends CanvasLayer
## Stylized gothic HUD: signal-driven only, zero gameplay logic.
## Panel (pips/bars/badge) + the plain summary Label the tests read.
## Display names only: ArmorState BOXERS reads as EMBER.

const TIER_NAMES: Array = ["DEAD", "EMBER", "SILVER", "GOLD"]
const TIER_COLORS: Array = [Color(0.4, 0.4, 0.45), Color(1, 0.3, 0.43), Color(0.78, 0.84, 0.9), Color(0.96, 0.77, 0.26)]
const DIM := Color(0.16, 0.16, 0.19)
const AMBER := Color(0.95, 0.78, 0.35)

var player: Node = null
@onready var label: Label = $Label
@onready var tier_label: Label = $Panel/VBox/ArmorRow/Tier
@onready var gold_label: Label = $Panel/VBox/Gold
@onready var shield_bar: ProgressBar = $Panel/VBox/ShieldRow/Bar
@onready var shield_cap: Label = $Panel/VBox/ShieldRow/Cap
@onready var spirit_bar: ProgressBar = $Panel/VBox/SpiritRow/Bar
@onready var spirit_cap: Label = $Panel/VBox/SpiritRow/Cap
var _shield_fill: StyleBoxFlat
var boss = null
var _boss_dead: bool = false
@onready var boss_panel: PanelContainer = $BossBar
@onready var boss_bar: ProgressBar = $BossBar/VBox/Bar
var _spirit_fill: StyleBoxFlat

func _ready() -> void:
	var panel_style := StyleBoxFlat.new()
	panel_style.bg_color = Color(0.055, 0.063, 0.11, 0.8)
	panel_style.border_color = Color(0.42, 0.38, 0.47)
	panel_style.set_border_width_all(1)
	panel_style.set_content_margin_all(10)
	$Panel.add_theme_stylebox_override("panel", panel_style)
	_shield_fill = _bar_style(shield_bar, Color(0.35, 0.55, 0.8))
	_spirit_fill = _bar_style(spirit_bar, Color(0.3, 0.85, 0.9))
	gold_label.add_theme_color_override("font_color", Color(0.96, 0.8, 0.35))
	var ps: Array = get_tree().get_nodes_in_group("player")
	if ps.size() > 0:
		player = ps[0]
		player.armor_changed.connect(_refresh2)
		player.throw_charges_changed.connect(_refresh2)
		player.shield_changed.connect(_refresh2)
		player.spirits_changed.connect(_refresh1)
		player.gold_changed.connect(_refresh1)
	_refresh()

## The HUD readies before the Warden joins the "enemies" group, so the
## boss hookup is retried from _process until it lands.
func _find_boss() -> void:
	for e in get_tree().get_nodes_in_group("enemies"):
		if e.has_signal("hp_changed"):
			boss = e
			_bar_style(boss_bar, Color(0.75, 0.15, 0.2))
			e.hp_changed.connect(_on_boss_hp)
			e.boss_died.connect(_on_boss_died)
			return

func _bar_allowed() -> bool:
	return boss == null or boss.get("show_boss_bar") != false

func _on_boss_hp(hp: int, hp_max: int) -> void:
	if _boss_dead or not _bar_allowed():
		return
	boss_panel.visible = true
	boss_bar.max_value = hp_max
	boss_bar.value = hp

func _on_boss_died() -> void:
	_boss_dead = true
	boss_panel.visible = false

func _process(_delta: float) -> void:
	if boss == null:
		_find_boss()
	# Zone 5 proximity also raises the boss bar (before first blood).
	if boss and not _boss_dead and not boss_panel.visible and player and _bar_allowed():
		var pp: Vector3 = player.global_position
		if pp.x > 43.0 and pp.z < -33.0 and pp.z > -55.0:
			_on_boss_hp(boss.hp, boss.hp_max)

func _bar_style(bar: ProgressBar, fill: Color) -> StyleBoxFlat:
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(0.08, 0.08, 0.11)
	bar.add_theme_stylebox_override("background", bg)
	var fg := StyleBoxFlat.new()
	fg.bg_color = fill
	bar.add_theme_stylebox_override("fill", fg)
	return fg

func _refresh1(_v) -> void: _refresh()
func _refresh2(_a, _b = null) -> void: _refresh()

func _refresh() -> void:
	if player == null:
		return
	var cfg = player.cfg
	var tier: int = player.armor.tier
	var hp: int = player.armor.hp(cfg)
	tier_label.text = TIER_NAMES[tier]
	tier_label.add_theme_color_override("font_color", TIER_COLORS[tier])
	for i in 3:
		var pip: ColorRect = $Panel/VBox/ArmorRow/Pips.get_child(i)
		pip.color = TIER_COLORS[tier] if i < hp else DIM
	shield_bar.max_value = cfg.shield_max_durability
	shield_bar.value = player.shield_durability
	shield_cap.text = "BROKEN" if player.shield_broken else "SHIELD"
	_shield_fill.bg_color = Color(0.85, 0.25, 0.25) if player.shield_broken else Color(0.35, 0.55, 0.8)
	var full: int = int(floor(player.throw_charges))
	for i in 3:
		var tp: ColorRect = $Panel/VBox/ThrowRow/Pips.get_child(i)
		tp.color = AMBER if i < full else (AMBER.darkened(0.45) if i == full and player.throw_charges - full >= 0.5 else DIM)
	spirit_bar.max_value = cfg.spirits_per_armor_upgrade
	spirit_bar.value = spirit_bar.max_value if tier >= 3 else player.spirits
	spirit_cap.text = "MAX" if tier >= 3 else "SPIRITS"
	gold_label.text = "GOLD %d" % player.unbanked_gold
	var spirit_txt: String = "%d (MAX)" % player.spirits if tier >= 3 else "%d/%d" % [player.spirits, cfg.spirits_per_armor_upgrade]
	label.text = "ARMOR %s (%d HP)   SHIELD %s   THROW %d/%d   SPIRITS %s   GOLD %d" % [
		TIER_NAMES[tier], hp, "BROKEN" if player.shield_broken else str(int(player.shield_durability)),
		full, cfg.throw_max_charges, spirit_txt, player.unbanked_gold]
