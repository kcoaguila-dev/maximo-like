class_name ShrineShopUI
extends CanvasLayer
## Shrine Offerings panel: obsidian-and-gold, built in code and
## styled through MenuStyle like the other overlays. Opening it
## pauses the tree; the focused button buys with A / click, and
## B or Esc closes. All pricing and eligibility come from the
## pure ShrineShop core; gold is spent banked-first through
## ShrineShop.spend_gold. Checkpoints and banking are never
## sold — they stay free shrine services.

const NAMES: Dictionary = {
	"gold_armor": "REFORGE GOLD ARMOR",
	"shield_refill": "REPAIR SHIELD + REFILL THROWS",
	"relic": "RELIC OFFERING",
	"extra_life": "EXTRA LIFE (+1)",
	# The curse is labeled in plain terms on the offering
	# itself — nobody buys a curse by accident.
	"glass_ember": "GLASS EMBER — CURSED: 1 HP, MELEE +40%, GAINS X2",
}
const RELIC_NAMES: Dictionary = {"flameblade": "FLAMEBLADE",
		"storm_boomerang": "STORM BOOMERANG", "quake_plunge": "QUAKE PLUNGE"}
const CUES: Dictionary = {"gold_armor": "armor_upgrade", "relic": "armor_upgrade",
		"shield_refill": "pickup", "extra_life": "pickup", "glass_ember": "armor_upgrade"}

var _player: Node = null
var _gold_label: Label = null
var _buttons: Dictionary = {}
var _pad_prev: int = 0

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	layer = 12
	visible = false
	var panel := PanelContainer.new()
	panel.set_anchors_preset(Control.PRESET_CENTER)
	panel.anchor_left = 0.5
	panel.anchor_top = 0.5
	panel.anchor_right = 0.5
	panel.anchor_bottom = 0.5
	panel.offset_left = -280.0
	panel.offset_top = -230.0
	panel.offset_right = 280.0
	panel.offset_bottom = 230.0
	panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	panel.add_theme_stylebox_override("panel", MenuStyle.panel_style())
	add_child(panel)
	var vb := VBoxContainer.new()
	vb.alignment = BoxContainer.ALIGNMENT_CENTER
	vb.add_theme_constant_override("separation", 12)
	panel.add_child(vb)
	var head := Label.new()
	head.text = "SHRINE OFFERINGS"
	head.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	MenuStyle.font_label(head, 26, MenuStyle.GOLD, true)
	vb.add_child(head)
	_gold_label = Label.new()
	_gold_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	MenuStyle.font_label(_gold_label, 15, Color(0.85, 0.84, 0.90))
	vb.add_child(_gold_label)
	for item in ShrineShop.ITEMS:
		var b := Button.new()
		MenuStyle.style_button(b)
		b.custom_minimum_size.x = 430.0
		b.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		var id: String = item
		b.pressed.connect(func() -> void: _buy(id))
		vb.add_child(b)
		_buttons[id] = b
	var hint := Label.new()
	hint.text = "A — BUY · B / ESC — CLOSE"
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	MenuStyle.font_label(hint, 12, Color(0.55, 0.54, 0.62))
	vb.add_child(hint)

func is_open() -> bool:
	return visible

func open(player: Node) -> void:
	_player = player
	visible = true
	add_to_group("shrine_shop_open")
	get_tree().paused = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_refresh()
	_focus_first.call_deferred()

func close() -> void:
	if not visible:
		return
	visible = false
	remove_from_group("shrine_shop_open")
	get_tree().paused = false
	_player = null

func _focus_first() -> void:
	for item in ShrineShop.ITEMS:
		var b: Button = _buttons[item]
		if not b.disabled:
			b.grab_focus()
			return

func _refresh() -> void:
	if _player == null:
		return
	var cfg: TuningConfig = _player.cfg
	var total: int = _player.banked_gold + _player.unbanked_gold
	_gold_label.text = "GOLD %d · %d BANKED" % [total, _player.banked_gold]
	var facts: Dictionary = _player.shrine_facts()
	for item in ShrineShop.ITEMS:
		var b: Button = _buttons[item]
		var c: int = ShrineShop.cost(item, cfg)
		var label: String = NAMES[item]
		if item == ShrineShop.RELIC:
			var next: String = ShrineShop.next_relic(facts["relics"])
			if next != "":
				label += ": " + RELIC_NAMES.get(next, next.to_upper())
		b.text = "%s — %d G" % [label, c]
		b.disabled = not ShrineShop.can_buy(item, total, facts, cfg)

func _buy(item_id: String) -> void:
	if _player == null:
		return
	var cfg: TuningConfig = _player.cfg
	var total: int = _player.banked_gold + _player.unbanked_gold
	if not ShrineShop.can_buy(item_id, total, _player.shrine_facts(), cfg):
		return
	var c: int = ShrineShop.cost(item_id, cfg)
	var res: Array = ShrineShop.spend_gold(_player.banked_gold, _player.unbanked_gold, c)
	_player.banked_gold = int(res[0])
	_player.unbanked_gold = int(res[1])
	_player.gold_changed.emit(_player.unbanked_gold)
	if not _player.apply_shrine_offering(item_id):
		return
	var am := get_tree().get_first_node_in_group("audio_manager")
	if am != null:
		am.play(CUES.get(item_id, "pickup"))
	var hud := get_tree().get_first_node_in_group("hud")
	if hud != null:
		hud.show_toast("OFFERING ACCEPTED — %s" % NAMES[item_id])
	_refresh()
	_focus_first.call_deferred()

func _input(event: InputEvent) -> void:
	if visible and event.is_action_pressed("ui_cancel"):
		close()
		get_viewport().set_input_as_handled()

func _process(_delta: float) -> void:
	if not visible:
		_pad_prev = 0
		return
	# Raw B edge closes (mirrors the menu overlay's pad polling).
	var mask: int = 0
	for dev in Input.get_connected_joypads():
		for b in 16:
			if Input.is_joy_button_pressed(dev, b):
				mask |= 1 << b
	var edges: int = mask & ~_pad_prev
	_pad_prev = mask
	if edges & (1 << JOY_BUTTON_B) != 0:
		close()
