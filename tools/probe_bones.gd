extends SceneTree
## Bone names of the KayKit Warrior rig (for the Warden's eye attach).
## godot --headless --path . --script res://tools/probe_bones.gd

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var inst = load("res://assets/packs/skeletons/Skeleton_Warrior.glb").instantiate()
	root.add_child(inst)
	await process_frame
	var sk: Skeleton3D = inst.get_node("Rig/Skeleton3D")
	var names: Array = []
	for i in sk.get_bone_count():
		names.append(sk.get_bone_name(i))
	print("PROBE bones=", names)
	quit()
