extends Node3D
## Stage 1 root: tracks the Warden kill as the stage-clear condition.

var cleared: bool = false
@onready var clear_label: Label = $ClearUI/Label

func _ready() -> void:
	var warden = get_node_or_null("Warden")
	if warden and warden.has_signal("boss_died"):
		warden.boss_died.connect(_on_boss_died)

func _on_boss_died() -> void:
	cleared = true
	clear_label.visible = true
