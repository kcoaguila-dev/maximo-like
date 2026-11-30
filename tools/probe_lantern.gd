extends SceneTree

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	for p in ["res://assets/packs/halloween/gltf/lantern_standing.gltf",
			"res://assets/packs/halloween/gltf/tree_dead_medium.gltf",
			"res://assets/packs/halloween/gltf/tree_dead_large.gltf",
			"res://assets/packs/halloween/gltf/bone_A.gltf",
			"res://assets/packs/dungeon/rubble_half.glb"]:
		var n: Node = load(p).instantiate()
		root.add_child(n)
		var a := AABB()
		var first := true
		for mi in n.find_children("", "MeshInstance3D", true, false):
			var b: AABB = (mi as MeshInstance3D).global_transform * (mi as MeshInstance3D).get_aabb()
			a = b if first else a.merge(b)
			first = false
		print(p.get_file(), " AABB size=", a.size, " pos=", a.position)
		n.queue_free()
	quit(0)
