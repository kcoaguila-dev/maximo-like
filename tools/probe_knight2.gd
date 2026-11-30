extends SceneTree
## Probe 2: Knight true height in Idle, attachment visibility, surfaces.

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var k: Node = load("res://assets/packs/hero/Knight.glb").instantiate()
	root.add_child(k)
	var ap: AnimationPlayer = k.get_node("AnimationPlayer")
	ap.play("Idle")
	for i in 10:
		await process_frame
	var skel: Skeleton3D = k.get_node("Rig/Skeleton3D")
	for bname in ["root", "hips", "chest", "head", "foot.l", "handslot.r", "handslot.l"]:
		var idx: int = skel.find_bone(bname)
		var gp: Transform3D = skel.get_bone_global_pose(idx)
		print("bone ", bname, " idx=", idx, " global_y=", snappedf(gp.origin.y, 0.01), " origin=", gp.origin)
	for att in ["1H_Sword", "2H_Sword", "Rectangle_Shield", "Round_Shield", "Badge_Shield", "Spike_Shield", "1H_Sword_Offhand", "Knight_Helmet", "Knight_Cape"]:
		var n: Node = skel.get_node_or_null(att)
		if n:
			print("attachment ", att, " visible=", (n as Node3D).visible, " bone=", (n as BoneAttachment3D).bone_name)
	for mi in k.find_children("", "MeshInstance3D", true, false):
		var m := mi as MeshInstance3D
		if m.get_parent() is BoneAttachment3D:
			continue
		print("mesh ", m.name, " surfaces=", m.mesh.get_surface_count(), " aabb=", m.get_aabb())
	quit(0)
