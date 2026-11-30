extends SceneTree
## Where is the Warrior's head/face? Part AABBs + head bone rest pose.
## godot --headless --path . --script res://tools/probe_head.gd

func _initialize() -> void:
	_run.call_deferred()

func _parts(n: Node) -> void:
	if n is MeshInstance3D and n.mesh != null:
		var b: AABB = n.mesh.get_aabb()
		print("PROBE part ", n.name, " center=", b.get_center(), " size=", b.size)
	for c in n.get_children():
		_parts(c)

func _run() -> void:
	var inst = load("res://assets/packs/skeletons/Skeleton_Warrior.glb").instantiate()
	root.add_child(inst)
	await process_frame
	_parts(inst)
	var sk: Skeleton3D = inst.get_node("Rig/Skeleton3D")
	var rest: Transform3D = sk.get_bone_global_rest(14)
	print("PROBE head bone rest origin=", rest.origin, " basis z=", rest.basis.z)
	quit()
