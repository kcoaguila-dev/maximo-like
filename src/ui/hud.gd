extends CanvasLayer
## Gothic HUD: signal-driven only, zero gameplay logic. All top-left
## art is drawn by HudArt (medallion / pips / bars / chevrons / coin);
## the hidden summary Label remains the plain-text readout the tests
## read. Display names only: ArmorState BOXERS reads as EMBER.

const TIER_NAMES: Array = ["DEAD", "EMBER", "SILVER", "GOLD"]

var player: Node = null
@onready var label: Label = $Label
@onready var art: Control = $HudArt
var boss = null
var _boss_dead: bool = false
@onready var boss_panel: PanelContainer = $BossBar
@onready var boss_bar: ProgressBar = $BossBar/VBox/Bar

func _ready() -> void:
	var panel_style := StyleBoxFlat.new()
	panel_style.bg_color = Color(0.05, 0.055, 0.10, 0.88)
	panel_style.border_color = Color(0.45, 0.42, 0.50)
	panel_style.set_border_width_all(1)
	panel_style.set_content_margin_all(10)
	boss_panel.add_theme_stylebox_override("panel", panel_style)
	_bar_style(boss_bar, Color(0.75, 0.15, 0.2))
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
	var full: int = int(floor(player.throw_charges))
	art.tier = tier
	art.hp = hp
	art.shield_frac = clampf(player.shield_durability / maxf(cfg.shield_max_durability, 1.0), 0.0, 1.0)
	art.shield_broken = player.shield_broken
	art.throw_full = full
	art.throw_half = full < 3 and player.throw_charges - full >= 0.5
	art.spirit_frac = 1.0 if tier >= 3 else clampf(
			float(player.spirits) / maxf(float(cfg.spirits_per_armor_upgrade), 1.0), 0.0, 1.0)
	art.gold = player.unbanked_gold
	art.queue_redraw()
	var spirit_txt: String = "%d (MAX)" % player.spirits if tier >= 3 else "%d/%d" % [player.spirits, cfg.spirits_per_armor_upgrade]
	label.text = "ARMOR %s (%d HP)   SHIELD %s   THROW %d/%d   SPIRITS %s   GOLD %d" % [
		TIER_NAMES[tier], hp, "BROKEN" if player.shield_broken else str(int(player.shield_durability)),
		full, cfg.throw_max_charges, spirit_txt, player.unbanked_gold]
