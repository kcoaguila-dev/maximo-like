extends Node
## Seals the arena: every "perimeter_wall" node gets an invisible 8 m
## StaticBody3D blocker flush above it, so no jump, double-jump, or
## mantle ever takes the player out of the stage. Interior ledges,
## pillars, and terraces are not in the group and stay climbable.

const BLOCKER_HEIGHT: float = 8.0

func _ready() -> void:
	for wall in get_tree().get_nodes_in_group("perimeter_wall"):
		if not (wall is CSGBox3D):
			continue
		var size: Vector3 = (wall as CSGBox3D).size
		var body := StaticBody3D.new()
		body.name = "PerimeterBlocker"
		body.add_to_group("perimeter_wall")
		var col := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(size.x, BLOCKER_HEIGHT, size.z)
		col.shape = box
		col.position = Vector3(0.0, size.y * 0.5 + BLOCKER_HEIGHT * 0.5, 0.0)
		body.add_child(col)
		wall.add_child(body)
