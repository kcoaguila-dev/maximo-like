class_name MovingPlatform
extends AnimatableBody3D
## Ferry platform: oscillates between start_pos and start_pos +
## travel_offset on a sine (position = start + offset * sin(t*speed),
## so it sweeps both sides of its start). sync_to_physics carries the
## player. The mesh wears Ps2Materials flagstone like the stage CSGs.

@export var travel_offset: Vector3 = Vector3(0, 0, 3.0)
@export var speed: float = 1.1

var start_pos: Vector3
var t: float = 0.0

@onready var mesh_node: MeshInstance3D = $Mesh

func _ready() -> void:
	sync_to_physics = true
	start_pos = global_position
	mesh_node.material_override = Ps2Materials.flagstone_material()

func _physics_process(delta: float) -> void:
	t += delta
	global_position = start_pos + travel_offset * sin(t * speed)
