extends Node3D
## Wrapper for the Blender-built Stage 1 terrain (stage01_terrain.glb):
## applies the vertex-color material (soft storybook palette, no pixel
## textures) and bakes trimesh collision from the same mesh at _ready,
## so the collision holes (trap room, undercroft) match the visuals.

func _ready() -> void:
	var mi := _find_mesh(self)
	if mi == null:
		return
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.roughness = 1.0
	mi.material_override = mat
	mi.create_trimesh_collision()
	# The terrain body joins "perimeter_wall": its cliff faces are
	# unclimbable, and try_mantle() refuses any collider in the group,
	# so the grid steps on a cliff slope can never be mantle-chained
	# out of the valley. Interior ledges/stones are separate bodies
	# and stay climbable. (PerimeterGuard ignores non-CSG members.)
	for child in mi.get_children():
		if child is StaticBody3D:
			child.add_to_group("perimeter_wall")

func _find_mesh(node: Node) -> MeshInstance3D:
	if node is MeshInstance3D:
		return node as MeshInstance3D
	for child in node.get_children():
		var found := _find_mesh(child)
		if found != null:
			return found
	return null
