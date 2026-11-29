class_name SealedGate
extends StaticBody3D
signal opened
## Iron portcullis sealing a path until every BellSwitch in the
## "switch" group has rung. On unlock the collision drops at once and
## the bars slide up 4 m — the way is passable while it rises.
## Switch linking is deferred one frame so sibling bells have joined
## their groups regardless of scene order.

var rung_count: int = 0
var total_switches: int = 0
var unlocked: bool = false
var start_y: float = 0.0
var rise: float = 0.0

@onready var shape_node: CollisionShape3D = $Collision

func _ready() -> void:
	start_y = global_position.y
	_link_switches.call_deferred()

func _link_switches() -> void:
	var switches: Array = get_tree().get_nodes_in_group("switch")
	total_switches = switches.size()
	for s in switches:
		if not s.rung.is_connected(_on_switch_rung):
			s.rung.connect(_on_switch_rung)

func _on_switch_rung(_switch_node) -> void:
	rung_count += 1
	if total_switches > 0 and rung_count >= total_switches and not unlocked:
		unlocked = true
		shape_node.disabled = true
		opened.emit()

func _physics_process(delta: float) -> void:
	if unlocked and rise < 4.0:
		rise = minf(rise + delta * 1.6, 4.0)
		global_position.y = start_y + rise

func is_open() -> bool:
	return unlocked and rise >= 4.0
