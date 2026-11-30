extends CanvasLayer
## Gothic HUD: signal-driven only, zero gameplay logic. All top-left
## art is drawn by HudArt (medallion / pips / bars / chevrons / coin);
## the hidden summary Label remains the plain-text readout the tests
## read. Display names only: ArmorState BOXERS reads as EMBER.

const TIER_NAMES: Array = ["DEAD", "EMBER", "SILVER", "GOLD"]
const RELIC_NAMES: Dictionary = {"flameblade": "FLAMEBLADE",
		"storm_boomerang": "STORM BOOMERANG", "quake_plunge": "QUAKE PLUNGE",
		"glass_ember": "GLASS EMBER"}
const SYNERGY_NAMES: Dictionary = {"cinder_quake": "CINDER QUAKE",
		"cinder_disc": "CINDER DISC", "tempest_counter": "TEMPEST COUNTER"}
const SYNERGY_BLURBS: Dictionary = {
	"cinder_quake": "SYNERGY - YOUR QUAKE PLUNGE LEAVES BURNING GROUND",
	"cinder_disc": "SYNERGY - YOUR THROWS BURN AND THE CHAIN LIGHTNING IGNITES",
	"tempest_counter": "SYNERGY - PERFECT PARRIES ANSWER WITH CHAIN LIGHTNING",
}
const FONT_B := preload("res://assets/fonts/Cinzel-Bold.ttf")
const FONT_R := preload("res://assets/fonts/Cinzel-Regular.ttf")

var player: Node = null
var toast: Label = null
var prompt_label: Label = null
var banner_title: Label = null
var banner_sub: Label = null
var _banner_tween: Tween = null
var _toast_left: float = 0.0
var death_rect: ColorRect = null
var death_banner: Label = null
var death_sub: Label = null
var _death_phase: int = 0  # 0 idle, 1 fading in, 2 hold, 3 fading out
var _death_t: float = 0.0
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
	# The death fade must keep animating even when the game-over
	# overlay pauses the tree.
	process_mode = Node.PROCESS_MODE_ALWAYS
	add_to_group("hud")
	_build_toast()
	_build_prompt()
	_build_banner()
	_build_death_overlay()
	var ps: Array = get_tree().get_nodes_in_group("player")
	if ps.size() > 0:
		player = ps[0]
		player.armor_changed.connect(_refresh2)
		player.throw_charges_changed.connect(_refresh2)
		player.shield_changed.connect(_refresh2)
		player.spirits_changed.connect(_refresh1)
		player.gold_changed.connect(_refresh1)
		player.lives_changed.connect(_refresh2)
		player.relic_acquired.connect(_on_relic)
		player.life_gained.connect(func() -> void: show_toast("EXTRA LIFE FOUND!"))
		player.death_begun.connect(_on_death_begun)
		player.respawned.connect(func() -> void:
			if _death_phase == 1 or _death_phase == 2:
				_death_phase = 3
				_death_t = 0.0)
		player.game_over.connect(func() -> void:
			if _death_phase == 1 or _death_phase == 2:
				_death_phase = 3
				_death_t = 0.0)
	_refresh()

func _build_toast() -> void:
	toast = Label.new()
	toast.set_anchors_preset(Control.PRESET_CENTER_TOP)
	toast.anchor_left = 0.5
	toast.anchor_right = 0.5
	toast.offset_left = -320.0
	toast.offset_right = 320.0
	toast.offset_top = 30.0
	toast.offset_bottom = 64.0
	toast.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	toast.add_theme_font_override("font", FONT_B)
	toast.add_theme_font_size_override("font_size", 21)
	toast.add_theme_color_override("font_color", Color(0.98, 0.83, 0.42))
	toast.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.85))
	toast.add_theme_constant_override("shadow_offset_x", 2)
	toast.add_theme_constant_override("shadow_offset_y", 2)
	toast.mouse_filter = Control.MOUSE_FILTER_IGNORE
	toast.visible = false
	add_child(toast)

func _build_prompt() -> void:
	prompt_label = Label.new()
	prompt_label.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	prompt_label.anchor_left = 0.5
	prompt_label.anchor_right = 0.5
	prompt_label.anchor_top = 1.0
	prompt_label.anchor_bottom = 1.0
	prompt_label.offset_left = -320.0
	prompt_label.offset_right = 320.0
	prompt_label.offset_top = -118.0
	prompt_label.offset_bottom = -92.0
	prompt_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	prompt_label.add_theme_font_override("font", FONT_R)
	prompt_label.add_theme_font_size_override("font_size", 15)
	prompt_label.add_theme_color_override("font_color", Color(0.88, 0.79, 0.52))
	prompt_label.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.85))
	prompt_label.add_theme_constant_override("shadow_offset_x", 2)
	prompt_label.add_theme_constant_override("shadow_offset_y", 2)
	prompt_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	prompt_label.visible = false
	add_child(prompt_label)

## Context prompt (shrine offerings etc.): "" hides it.
func set_interact_prompt(text: String) -> void:
	if prompt_label == null:
		return
	prompt_label.text = text
	prompt_label.visible = text != ""

## --- Relic grant banner -----------------------------------------
## Picking up a relic must SAY what it does (a name-only toast
## taught Kazuo nothing; he held the storm badge and saw "no
## visual difference"). Title + one plain line, top-center.
const RELIC_BLURBS: Dictionary = {
	"flameblade": "YOUR SWORD BURNS - MELEE HITS DEAL +50%",
	"storm_boomerang": "YOUR SHIELD THROW CHAINS LIGHTNING TO FOES NEARBY",
	"quake_plunge": "YOUR PLUNGE SLAMS OUT A SHOCKWAVE",
	"glass_ember": "CURSED - ARMOR CAPPED AT EMBER (1 HP), MELEE +40%, GAINS X2",
}

var _synergies_seen: Dictionary = {}

func _build_banner() -> void:
	banner_title = _banner_label(30, 118.0)
	banner_sub = _banner_label(15, 158.0)

func _banner_label(size: int, top: float) -> Label:
	var l := Label.new()
	l.set_anchors_preset(Control.PRESET_CENTER_TOP)
	l.anchor_left = 0.5
	l.anchor_right = 0.5
	l.offset_left = -420.0
	l.offset_right = 420.0
	l.offset_top = top
	l.offset_bottom = top + 34.0
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.add_theme_font_override("font", FONT_B)
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", Color(0.95, 0.82, 0.45))
	l.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.9))
	l.add_theme_constant_override("shadow_offset_x", 2)
	l.add_theme_constant_override("shadow_offset_y", 2)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.visible = false
	add_child(l)
	return l

func show_relic_banner(relic_id: String) -> void:
	if banner_title == null or not RELIC_BLURBS.has(relic_id):
		return
	_show_banner(str(RELIC_NAMES.get(relic_id, relic_id.to_upper())), str(RELIC_BLURBS[relic_id]))

func show_synergy_banner(synergy_id: String) -> void:
	if banner_title == null or not SYNERGY_BLURBS.has(synergy_id):
		return
	_show_banner(str(SYNERGY_NAMES.get(synergy_id, synergy_id.to_upper())), str(SYNERGY_BLURBS[synergy_id]))

func _show_banner(title_text: String, sub_text: String) -> void:
	banner_title.text = title_text
	banner_sub.text = sub_text
	if _banner_tween != null and _banner_tween.is_valid():
		_banner_tween.kill()
	for l in [banner_title, banner_sub]:
		l.visible = true
		l.modulate.a = 0.0
	_banner_tween = create_tween()
	_banner_tween.tween_property(banner_title, "modulate:a", 1.0, 0.25)
	_banner_tween.parallel().tween_property(banner_sub, "modulate:a", 1.0, 0.25)
	_banner_tween.tween_interval(2.6)
	_banner_tween.tween_property(banner_title, "modulate:a", 0.0, 0.5)
	_banner_tween.parallel().tween_property(banner_sub, "modulate:a", 0.0, 0.5)
	_banner_tween.tween_callback(func() -> void:
		banner_title.visible = false
		banner_sub.visible = false)


func show_toast(text: String) -> void:
	toast.text = text
	toast.visible = true
	toast.modulate.a = 1.0
	_toast_left = 2.2

func _on_relic(relic_id: String) -> void:
	show_relic_banner(relic_id)
	_refresh()
	# Phase C: a grant that completes a synergy is bigger news
	# than the relic itself — its banner takes the slot.
	if player != null and player.relics != null:
		for sid in RelicState.SYNERGIES:
			if not _synergies_seen.has(sid) and player.relics.has_synergy(sid):
				_synergies_seen[sid] = true
				show_synergy_banner(sid)
				break

func _build_death_overlay() -> void:
	death_rect = ColorRect.new()
	death_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	death_rect.color = Color(0.01, 0.01, 0.03, 1.0)
	death_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	death_rect.visible = false
	add_child(death_rect)
	death_banner = Label.new()
	death_banner.set_anchors_preset(Control.PRESET_CENTER)
	death_banner.anchor_left = 0.5
	death_banner.anchor_right = 0.5
	death_banner.anchor_top = 0.5
	death_banner.anchor_bottom = 0.5
	death_banner.offset_left = -340.0
	death_banner.offset_right = 340.0
	death_banner.offset_top = -52.0
	death_banner.offset_bottom = -6.0
	death_banner.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	death_banner.add_theme_font_override("font", FONT_B)
	death_banner.add_theme_font_size_override("font_size", 38)
	death_banner.add_theme_color_override("font_color", Color(1.0, 0.45, 0.25))
	death_banner.text = "EMBER EXTINGUISHED"
	death_banner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	death_banner.visible = false
	add_child(death_banner)
	death_sub = Label.new()
	death_sub.set_anchors_preset(Control.PRESET_CENTER)
	death_sub.anchor_left = 0.5
	death_sub.anchor_right = 0.5
	death_sub.anchor_top = 0.5
	death_sub.anchor_bottom = 0.5
	death_sub.offset_left = -340.0
	death_sub.offset_right = 340.0
	death_sub.offset_top = 2.0
	death_sub.offset_bottom = 30.0
	death_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	death_sub.add_theme_font_override("font", FONT_R)
	death_sub.add_theme_font_size_override("font_size", 16)
	death_sub.add_theme_color_override("font_color", Color(0.75, 0.74, 0.80))
	death_sub.mouse_filter = Control.MOUSE_FILTER_IGNORE
	death_sub.visible = false
	add_child(death_sub)

func _on_death_begun(dropped: int) -> void:
	death_sub.text = "%d GOLD LEFT AT YOUR GRAVE" % dropped if dropped > 0 \
			else "YOUR GRAVE HOLDS NOTHING"
	death_rect.visible = true
	death_banner.visible = true
	death_sub.visible = true
	_death_phase = 1
	_death_t = 0.0

func _tick_overlays(delta: float) -> void:
	if _toast_left > 0.0:
		_toast_left -= delta
		if _toast_left <= 0.0:
			toast.visible = false
		elif _toast_left < 0.4:
			toast.modulate.a = _toast_left / 0.4
	if _death_phase == 0:
		return
	_death_t += delta
	if _death_phase == 1:
		# Fade in across the 0.6-1.4 s window of the death beat.
		death_rect.modulate.a = clampf(_death_t / 0.8, 0.0, 1.0) * 0.88
		var ba: float = clampf((_death_t - 0.35) / 0.65, 0.0, 1.0)
		death_banner.modulate.a = ba
		death_sub.modulate.a = ba
		if _death_t >= 0.8:
			_death_phase = 2
	elif _death_phase == 3:
		var a: float = clampf(1.0 - _death_t / 0.4, 0.0, 1.0)
		death_rect.modulate.a = a * 0.88
		death_banner.modulate.a = a
		death_sub.modulate.a = a
		if _death_t >= 0.4:
			_death_phase = 0
			death_rect.visible = false
			death_banner.visible = false
			death_sub.visible = false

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

func _process(delta: float) -> void:
	_tick_overlays(delta)
	if boss != null and not is_instance_valid(boss):
		boss = null  # freed (boss killed / scene changed): stop polling it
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
	art.lives = player.lives
	art.relics = player.relics.ids() if player.relics != null else []
	art.queue_redraw()
	var spirit_txt: String = "%d (MAX)" % player.spirits if tier >= 3 else "%d/%d" % [player.spirits, cfg.spirits_per_armor_upgrade]
	label.text = "ARMOR %s (%d HP)   SHIELD %s   THROW %d/%d   SPIRITS %s   GOLD %d" % [
		TIER_NAMES[tier], hp, "BROKEN" if player.shield_broken else str(int(player.shield_durability)),
		full, cfg.throw_max_charges, spirit_txt, player.unbanked_gold]
