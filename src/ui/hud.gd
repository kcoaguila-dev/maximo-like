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
	var grim_pct: int = int(100.0 * player.grim_gauge / player.cfg.grim_max)
	if player.grim_active:
		grim_pct = 100
	label.text = "ARMOR %s (%d HP)   SHIELD %s   GRIM %d%%%s   SPIRITS %d   GOLD %d" % [
		tier_names[tier], player.armor.hp(player.cfg),
		"BROKEN" if player.shield_broken else str(int(player.shield_durability)),
		grim_pct, " ACTIVE" if player.grim_active else "",
		player.spirits, player.unbanked_gold]
