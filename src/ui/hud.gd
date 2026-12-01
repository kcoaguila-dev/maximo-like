extends CanvasLayer
## Gothic HUD: signal-driven only, zero gameplay logic. All top-left
## art is drawn by HudArt (medallion / pips / bars / coin);
## the hidden summary Label remains the plain-text readout the tests
## read. Display names only: ArmorState BOXERS reads as EMBER.

const TIER_NAMES: Array = ["DEAD", "EMBER", "SILVER", "GOLD"]
const FONT_B := preload("res://assets/fonts/Cinzel-Bold.ttf")
const FONT_R := preload("res://assets/fonts/Cinzel-Regular.ttf")

var player: Node = null
var toast: Label = null
var prompt_label: Label = null
var key_prompt: Control = null
var key_prompt_title: Label = null
var key_prompt_sub: Label = null
var banner_title: Label = null
var banner_sub: Label = null
var banners: HudBanners = null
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
	_build_key_prompt()
	banners = HudBanners.new()
	add_child(banners)
	banners.build()
	banner_title = banners.title_label
	banner_sub = banners.sub_label
	_build_death_overlay()
	# One deferred retry if the player is not in the tree yet
	# (scene-ordering hazard for future stages) — the exact
	# CombatVfx._ready pattern. _wire_player itself never
	# re-defers: in a playerless scene (UI test, hub screen)
	# the HUD simply stays unwired instead of deferring
	# itself every idle frame forever.
	if get_tree().get_nodes_in_group("player").is_empty():
		_wire_player.call_deferred()
	else:
		_wire_player()

## Player signal hookup, extracted from _ready (2026-12-01
## audit). Returns silently when already wired or when no
## player exists yet; the single retry lives in _ready.
func _wire_player() -> void:
	if player != null:
		return
	var ps: Array = get_tree().get_nodes_in_group("player")
	if ps.is_empty():
		return
	player = ps[0]
	player.armor_changed.connect(_refresh2)
	player.shield_changed.connect(_refresh2)
	player.spirits_changed.connect(_refresh1)
	if player.has_signal("soul_weapon_drawn"):
		player.soul_weapon_drawn.connect(func() -> void: _refresh())
		player.soul_weapon_sheathed.connect(func() -> void: _refresh())
		player.arsenal_changed.connect(_refresh1)
	player.gold_changed.connect(_refresh1)
	player.lives_changed.connect(_refresh2)
	player.relic_acquired.connect(_on_relic)
	if player.has_signal("gate_key_acquired"):
		player.gate_key_acquired.connect(func() -> void:
			_refresh()
			show_banner("BELFRY KEY CLAIMED", "THE SEALED GATE WILL OPEN FOR YOU"))
	player.life_gained.connect(func() -> void: show_toast("EXTRA LIFE FOUND!"))
	player.death_begun.connect(_on_death_begun)
	player.respawned.connect(func() -> void:
		_refresh()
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

## Key-required prompt (SealedGate, key mode): a dedicated
## element above the context-prompt line — the golden key
## glyph, what is missing, and who holds it. The gate drives
## it through set_key_prompt; carrying the key unlocks the
## gate on approach instead (its own banner confirms).
func _build_key_prompt() -> void:
	key_prompt = Control.new()
	key_prompt.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	key_prompt.anchor_left = 0.5
	key_prompt.anchor_right = 0.5
	key_prompt.anchor_top = 1.0
	key_prompt.anchor_bottom = 1.0
	key_prompt.offset_left = -250.0
	key_prompt.offset_right = 250.0
	key_prompt.offset_top = -196.0
	key_prompt.offset_bottom = -132.0
	key_prompt.mouse_filter = Control.MOUSE_FILTER_IGNORE
	key_prompt.visible = false
	add_child(key_prompt)
	var glyph := KeyGlyph.new()
	glyph.offset_left = 58.0
	glyph.offset_top = 12.0
	glyph.offset_right = 98.0
	glyph.offset_bottom = 52.0
	glyph.mouse_filter = Control.MOUSE_FILTER_IGNORE
	key_prompt.add_child(glyph)
	key_prompt_title = Label.new()
	key_prompt_title.offset_left = 114.0
	key_prompt_title.offset_right = 500.0
	key_prompt_title.offset_top = 4.0
	key_prompt_title.offset_bottom = 32.0
	key_prompt_title.add_theme_font_override("font", FONT_B)
	key_prompt_title.add_theme_font_size_override("font_size", 20)
	key_prompt_title.add_theme_color_override("font_color", Color(0.98, 0.62, 0.30))
	key_prompt_title.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.85))
	key_prompt_title.add_theme_constant_override("shadow_offset_x", 2)
	key_prompt_title.add_theme_constant_override("shadow_offset_y", 2)
	key_prompt_title.text = "BELFRY KEY REQUIRED"
	key_prompt_title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	key_prompt.add_child(key_prompt_title)
	key_prompt_sub = Label.new()
	key_prompt_sub.offset_left = 114.0
	key_prompt_sub.offset_right = 500.0
	key_prompt_sub.offset_top = 34.0
	key_prompt_sub.offset_bottom = 58.0
	key_prompt_sub.add_theme_font_override("font", FONT_R)
	key_prompt_sub.add_theme_font_size_override("font_size", 14)
	key_prompt_sub.add_theme_color_override("font_color", Color(0.88, 0.79, 0.52))
	key_prompt_sub.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.85))
	key_prompt_sub.add_theme_constant_override("shadow_offset_x", 2)
	key_prompt_sub.add_theme_constant_override("shadow_offset_y", 2)
	key_prompt_sub.text = "THE CRYPT CAPTAIN ON THE GATE APPROACH HOLDS IT"
	key_prompt_sub.mouse_filter = Control.MOUSE_FILTER_IGNORE
	key_prompt.add_child(key_prompt_sub)

func set_key_prompt(showing: bool) -> void:
	if key_prompt == null:
		return
	key_prompt.visible = showing

## --- Relic grant banner (component: hud_banners.gd) ------------
func show_relic_banner(relic_id: String) -> void:
	if banners != null:
		banners.show_relic_banner(relic_id)

func show_synergy_banner(synergy_id: String) -> void:
	if banners != null:
		banners.show_synergy_banner(synergy_id)

func show_banner(title_text: String, sub_text: String) -> void:
	if banners != null:
		banners.show_banner(title_text, sub_text)

func show_toast(text: String) -> void:
	toast.text = text
	toast.visible = true
	toast.modulate.a = 1.0
	_toast_left = 2.2

func _on_relic(relic_id: String) -> void:
	if banners != null:
		banners.note_relic(player, relic_id)
	_refresh()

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
	art.tier = tier
	art.hp = hp
	art.shield_frac = clampf(player.shield_durability / maxf(cfg.shield_max_durability, 1.0), 0.0, 1.0)
	art.shield_broken = player.shield_broken
	art.shield_throw_frac = clampf(cfg.shield_throw_cost / maxf(cfg.shield_max_durability, 1.0), 0.0, 1.0)
	# Soul Weapon charges (Part 1): pips + partial + weapon name.
	var charges: int = player.soul_charges()
	art.soul_charges = charges
	art.soul_max = cfg.soul_weapon_max_charges
	art.soul_partial = 0.0
	if charges < cfg.soul_weapon_max_charges and cfg.spirits_per_soul_charge > 0:
		art.soul_partial = clampf(float(player.spirits - charges * cfg.spirits_per_soul_charge)
				/ float(cfg.spirits_per_soul_charge), 0.0, 1.0)
	art.soul_active = player.soul_weapon_active
	art.soul_name = ArsenalState.display_name(player.arsenal.equipped) if player.arsenal != null else ""
	art.gold = player.unbanked_gold
	art.lives = player.lives
	art.has_key = player.has_gate_key
	art.key_count = 1 if player.has_gate_key else 0
	art.relics = player.relics.ids() if player.relics != null else []
	art.queue_redraw()
	label.text = "ARMOR %s (%d HP)   SHIELD %s   SOUL %d/%d %s   GOLD %d" % [
		TIER_NAMES[tier], hp, "BROKEN" if player.shield_broken else str(int(player.shield_durability)),
		charges, cfg.soul_weapon_max_charges,
		art.soul_name, player.unbanked_gold]
