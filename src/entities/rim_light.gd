extends Node
## Storybook rim light: walks the owning entity's meshes at _ready and
## adds the shared fresnel rim material as a next_pass overlay, so the
## hero and enemies pop against the moonlit valley (Death's Door /
## Blue Fire style). Attach as a child node named "RimLight" on the
## player and enemy scenes; purely visual, no gameplay effect.

const RIM := preload("res://assets/rim_material.tres")

func _ready() -> void:
	# Web trim (2026-12-02): the rim next_pass roughly doubles
	# a skinned mesh's draw calls. On WebGL2 only the hero
	# keeps it — enemies stay readable through their telegraph
	# flashes and blob shadows — while desktop is unchanged.
	if OS.has_feature("web") and get_parent() is EnemyBase:
		return
	_apply(get_parent())

func _apply(node: Node) -> void:
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		var active := mi.get_active_material(0)
		if active is BaseMaterial3D:
			var dup := (active as BaseMaterial3D).duplicate() as BaseMaterial3D
			dup.next_pass = RIM
			mi.material_override = dup
	for child in node.get_children():
		if child != self:
			_apply(child)
