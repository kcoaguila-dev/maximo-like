extends SceneTree

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var mage: Node = load("res://assets/packs/skeletons/Skeleton_Mage.glb").instantiate()
	root.add_child(mage)
	var skel: Skeleton3D = mage.get_node("Rig/Skeleton3D")
	for i in skel.get_bone_count():
		var n := skel.get_bone_name(i)
		if "hand" in n or "head" in n or n == "chest":
			print("bone ", i, " = ", n)
	var staff: Node = load("res://assets/packs/skeletons/weapons/staff.gltf").instantiate()
	root.add_child(staff)
	var a := AABB()
	var first := true
	for mi in staff.find_children("", "MeshInstance3D", true, false):
		var b: AABB = (mi as MeshInstance3D).global_transform * (mi as MeshInstance3D).get_aabb()
		a = b if first else a.merge(b)
		first = false
	print("STAFF AABB ", a)
	quit(0)
