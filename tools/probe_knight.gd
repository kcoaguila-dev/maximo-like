extends SceneTree
## One-off probe: Knight.glb structure, bones, clips, size.

func _initialize() -> void:
	_run.call_deferred()

func dump(n: Node, depth: int) -> void:
	var extra := ""
	if n is Skeleton3D:
		var names: Array = []
		for i in (n as Skeleton3D).get_bone_count():
			names.append((n as Skeleton3D).get_bone_name(i))
		extra = " bones=" + str(names)
	if n is AnimationPlayer:
		extra = " clips=" + str((n as AnimationPlayer).get_animation_list())
	print("  ".repeat(depth), n.name, " [", n.get_class(), "]", extra)
	for c in n.get_children():
		dump(c, depth + 1)

func _run() -> void:
	var ps: PackedScene = load("res://assets/packs/hero/Knight.glb")
	var k: Node = ps.instantiate()
	root.add_child(k)
	dump(k, 0)
	var aabb := AABB()
	var first := true
	for mi in k.find_children("", "MeshInstance3D", true, false):
		var b: AABB = (mi as MeshInstance3D).global_transform * (mi as MeshInstance3D).get_aabb()
		aabb = b if first else aabb.merge(b)
		first = false
	print("KNIGHT AABB size=", aabb.size, " pos=", aabb.position)
	for p in ["res://assets/packs/hero/sword_1handed.gltf", "res://assets/packs/hero/shield_square.gltf"]:
		var w: Node = load(p).instantiate()
		root.add_child(w)
		var wa := AABB()
		var wf := true
		for mi in w.find_children("", "MeshInstance3D", true, false):
			var b2: AABB = (mi as MeshInstance3D).global_transform * (mi as MeshInstance3D).get_aabb()
			wa = b2 if wf else wa.merge(b2)
			wf = false
		print(p.get_file(), " AABB size=", wa.size, " pos=", wa.position)
	quit(0)
