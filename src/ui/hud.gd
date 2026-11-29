extends CanvasLayer
## HUD: subscribes to player signals only; zero gameplay logic (CONTROL_DOC).
## Display names only: the 1-HP tier (ArmorState BOXERS) reads as EMBER.

@onready var label: Label = $Label
var player: Node = null

func _ready() -> void:
	var ps: Array = get_tree().get_nodes_in_group("player")
	if ps.size() > 0:
		player = ps[0]
		player.armor_changed.connect(_refresh2)
		player.throw_charges_changed.connect(_refresh2)
		player.shield_changed.connect(_refresh2)
		player.spirits_changed.connect(_refresh1)
		player.gold_changed.connect(_refresh1)
	_refresh()

func _refresh1(_v) -> void: _refresh()
func _refresh2(_a, _b = null) -> void: _refresh()

func _refresh() -> void:
	if player == null:
		return
	var tier_names: Array = ["DEAD", "EMBER", "SILVER", "GOLD"]
	var tier: int = player.armor.tier
	var spirit_txt: String = "%d (MAX)" % player.spirits if tier >= 3 else "%d/%d" % [player.spirits, player.cfg.spirits_per_armor_upgrade]
	label.text = "ARMOR %s (%d HP)   SHIELD %s   THROW %d/%d   SPIRITS %s   GOLD %d" % [
		tier_names[tier], player.armor.hp(player.cfg),
		"BROKEN" if player.shield_broken else str(int(player.shield_durability)),
		int(floor(player.throw_charges)), player.cfg.throw_max_charges,
		spirit_txt, player.unbanked_gold]
