extends Node3D
## Wrapper for the Blender-built Stage 1 v2 terrain
## (stage01_v2_terrain.glb): applies the textured blend material
## (grass/dirt/cobble/rock via vertex weights + slope) and bakes
## trimesh collision from the same mesh at _ready. The terrain body
## joins "perimeter_wall": its cliff faces are unclimbable, and
## try_mantle() refuses any collider in the group, so the grid steps
## on a cliff slope can never be mantle-chained out of the valley.

const TERRAIN_MATERIAL := preload("res://assets/terrain_material.tres")

func _ready() -> void:
	# Stage-load hook for the web-only render profile
	# (no-op on desktop; see web_render_profile.gd).
	WebRenderProfile.apply(get_parent())
	var mi := _find_mesh(self)
	if mi == null:
		return
	mi.material_override = TERRAIN_MATERIAL
	mi.create_trimesh_collision()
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
