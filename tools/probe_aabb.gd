extends SceneTree
## One-off probe: local AABBs of pack models whose orientation/thickness
## the polish pass depends on.
## godot --headless --path . --script res://tools/probe_aabb.gd

func _initialize() -> void:
	_run.call_deferred()

func _meshes(n: Node, acc: Array) -> void:
	if n is MeshInstance3D and n.mesh != null:
		acc.append(n)
	for c in n.get_children():
		_meshes(c, acc)

func _run() -> void:
	var paths: Array = [
		"res://assets/packs/dungeon/barrier.gltf.glb",
		"res://assets/packs/dungeon/rubble_large.gltf.glb",
		"res://assets/packs/dungeon/rubble_half.gltf.glb",
		"res://assets/packs/dungeon/floor_tile_small.gltf.glb",
		"res://assets/packs/dungeon/floor_tile_small_broken_A.gltf.glb",
		"res://assets/packs/dungeon/wall_half.gltf.glb",
		"res://assets/packs/dungeon/torch_lit.gltf.glb",
		"res://assets/packs/skeletons/Skeleton_Warrior.glb",
	]
	for p in paths:
		var inst = load(p).instantiate()
		root.add_child(inst)
		await process_frame
		var acc: Array = []
		_meshes(inst, acc)
		var box: AABB
		var first: bool = true
		for mi in acc:
			var b: AABB = mi.transform * mi.mesh.get_aabb()
			if first:
				box = b
				first = false
			else:
				box = box.merge(b)
		print("AABB ", p.get_file(), " pos=", box.position, " size=", box.size, " parts=", acc.size())
		inst.queue_free()
	quit()
