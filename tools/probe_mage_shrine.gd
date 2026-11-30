extends SceneTree

func _initialize() -> void:
	_run.call_deferred()

func dump(n: Node, depth: int) -> void:
	var extra := ""
	if n is Skeleton3D:
		extra = " bones=" + str((n as Skeleton3D).get_bone_count())
	if n is AnimationPlayer:
		extra = " clips=" + str((n as AnimationPlayer).get_animation_list())
	print("  ".repeat(depth), n.name, " [", n.get_class(), "]", extra)
	for c in n.get_children():
		dump(c, depth + 1)

func aabb_of(n: Node) -> AABB:
	var a := AABB()
	var first := true
	for mi in n.find_children("", "MeshInstance3D", true, false):
		var b: AABB = (mi as MeshInstance3D).global_transform * (mi as MeshInstance3D).get_aabb()
		a = b if first else a.merge(b)
		first = false
	return a

func _run() -> void:
	var mage: Node = load("res://assets/packs/skeletons/Skeleton_Mage.glb").instantiate()
	root.add_child(mage)
	dump(mage, 0)
	print("MAGE AABB ", aabb_of(mage))
	for p in ["res://assets/packs/halloween/gltf/shrine.gltf",
			"res://assets/packs/halloween/gltf/tree_dead_large_decorated.gltf",
			"res://assets/packs/halloween/gltf/tree_dead_medium.gltf"]:
		var n: Node = load(p).instantiate()
		root.add_child(n)
		print(p.get_file(), " AABB ", aabb_of(n))
		n.queue_free()
	quit(0)
