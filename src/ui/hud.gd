extends CanvasLayer
## HUD: subscribes to player signals only; zero gameplay logic (CONTROL_DOC).

@onready var label: Label = $Label
var player: Node = null

func _ready() -> void:
	var ps: Array = get_tree().get_nodes_in_group("player")
	if ps.size() > 0:
		player = ps[0]
		player.armor_changed.connect(_refresh)
		player.grim_changed.connect(_refresh2)
		player.grim_active_changed.connect(func(_a: bool, _t: float, _d: float) -> void: _refresh())
		player.shield_changed.connect(_refresh2)
		player.spirits_changed.connect(_refresh1)
		player.gold_changed.connect(_refresh1)
	_refresh()

func _refresh1(_v: int) -> void: _refresh()
func _refresh2(_a, _b = null) -> void: _refresh()

func _refresh(_t: int = -1, _h: int = -1) -> void:
	if player == null:
		return
	var tier_names: Array = ["DEAD", "BOXERS", "SILVER", "GOLD"]
	var tier: int = player.armor.tier
	var grim_txt: String = str(int(100.0 * player.grim_gauge / player.cfg.grim_max)) + "%"
	if player.grim_active:
		grim_txt = "ACTIVE %.1fs" % player.grim_time_left
	var spirit_txt: String = "%d (MAX)" % player.spirits if player.armor.tier >= 3 else "%d/%d" % [player.spirits, player.cfg.spirits_per_armor_upgrade]
	label.text = "ARMOR %s (%d HP)   SHIELD %s   GRIM %s   SPIRITS %s   GOLD %d" % [
		tier_names[tier], player.armor.hp(player.cfg),
		"BROKEN" if player.shield_broken else str(int(player.shield_durability)),
		grim_txt,
		spirit_txt, player.unbanked_gold]
