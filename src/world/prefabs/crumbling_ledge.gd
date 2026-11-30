extends StaticBody3D
## Crumbling tombstone platform: shakes after being stood on, drops away,
## then reforms. Detection via its top Area3D.

var stood_time: float = 0.0
var gone_time: float = -1.0
var occupied: bool = false
@onready var shape_node: CollisionShape3D = $Collision
@onready var mesh_node: MeshInstance3D = $Mesh

func _ready() -> void:
	add_to_group("crumbling")  # never a "safe ground" anchor for gold graves
	$Top.body_entered.connect(func(_b): occupied = true)
	$Top.body_exited.connect(func(_b): occupied = false)

func _physics_process(delta: float) -> void:
	if gone_time >= 0.0:
		gone_time += delta
		if gone_time > 2.5:
			gone_time = -1.0
			stood_time = 0.0
			shape_node.disabled = false
			mesh_node.visible = true
		return
	if occupied:
		stood_time += delta
		if stood_time > 0.8:
			shape_node.disabled = true
			mesh_node.visible = false
			gone_time = 0.0
	else:
		stood_time = maxf(stood_time - delta, 0.0)
