class_name HudBanners
extends Node
## Relic / synergy banner component (Phase E split of hud.gd):
## owns the two top-center banner labels, their fade tween, the
## display copy, and the "which synergies were already
## announced" memory. The HUD owns one instance as a child and
## delegates its banner entry points here; HUD.banner_title /
## banner_sub keep pointing at these labels for the suites.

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
## Picking up a relic must SAY what it does (a name-only toast
## taught Kazuo nothing; he held the storm badge and saw "no
## visual difference"). Title + one plain line, top-center.
const RELIC_BLURBS: Dictionary = {
	"flameblade": "YOUR SWORD BURNS - MELEE HITS DEAL +50%",
	"storm_boomerang": "YOUR SHIELD THROW CHAINS LIGHTNING TO FOES NEARBY",
	"quake_plunge": "YOUR PLUNGE SLAMS OUT A SHOCKWAVE",
	"glass_ember": "CURSED - ARMOR CAPPED AT EMBER (1 HP), MELEE +40%, GAINS X2",
}
const FONT_B := preload("res://assets/fonts/Cinzel-Bold.ttf")

var title_label: Label = null
var sub_label: Label = null
var _tween: Tween = null
var _synergies_seen: Dictionary = {}

func build() -> void:
	title_label = _make_label(30, 118.0)
	sub_label = _make_label(15, 158.0)

func _make_label(size: int, top: float) -> Label:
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

## Generic headline banner for world events that are neither
## relics nor synergies (Part 2: the Belfry key, the gate, the
## Soul Greatsword vault). Same slot, same fade as the others.
func show_banner(title_text: String, sub_text: String) -> void:
	if title_label == null:
		return
	_show(title_text, sub_text)

func show_relic_banner(relic_id: String) -> void:
	if title_label == null or not RELIC_BLURBS.has(relic_id):
		return
	_show(str(RELIC_NAMES.get(relic_id, relic_id.to_upper())), str(RELIC_BLURBS[relic_id]))

func show_synergy_banner(synergy_id: String) -> void:
	if title_label == null or not SYNERGY_BLURBS.has(synergy_id):
		return
	_show(str(SYNERGY_NAMES.get(synergy_id, synergy_id.to_upper())), str(SYNERGY_BLURBS[synergy_id]))

## A grant that completes a synergy is bigger news than the
## relic itself — its banner takes the slot (once per synergy).
func note_relic(player, relic_id: String) -> void:
	show_relic_banner(relic_id)
	if player != null and player.relics != null:
		for sid in RelicState.SYNERGIES:
			if not _synergies_seen.has(sid) and player.relics.has_synergy(sid):
				_synergies_seen[sid] = true
				show_synergy_banner(sid)
				break

func _show(title_text: String, sub_text: String) -> void:
	title_label.text = title_text
	sub_label.text = sub_text
	if _tween != null and _tween.is_valid():
		_tween.kill()
	for l in [title_label, sub_label]:
		l.visible = true
		l.modulate.a = 0.0
	_tween = create_tween()
	_tween.tween_property(title_label, "modulate:a", 1.0, 0.25)
	_tween.parallel().tween_property(sub_label, "modulate:a", 1.0, 0.25)
	_tween.tween_interval(2.6)
	_tween.tween_property(title_label, "modulate:a", 0.0, 0.5)
	_tween.parallel().tween_property(sub_label, "modulate:a", 0.0, 0.5)
	_tween.tween_callback(func() -> void:
		title_label.visible = false
		sub_label.visible = false)
