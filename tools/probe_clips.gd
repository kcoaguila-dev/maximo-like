extends SceneTree
## One-off probe: list embedded AnimationPlayer clips per rig GLB.

func _initialize() -> void:
	for path in ["res://assets/packs/hero/Knight.glb",
			"res://assets/packs/skeletons/Skeleton_Minion.glb",
			"res://assets/packs/skeletons/Skeleton_Warrior.glb",
			"res://assets/packs/skeletons/Skeleton_Mage.glb"]:
		var sc: PackedScene = load(path)
		var n: Node = sc.instantiate()
		var ap: AnimationPlayer = null
		for c in n.find_children("*", "AnimationPlayer", true, false):
			ap = c
		print("== ", path.get_file())
		if ap:
			var names: Array = ap.get_animation_list()
			names.sort()
			print("count=", names.size())
			for a in names:
				print("  ", a)
		else:
			print("  NO AnimationPlayer")
		n.free()
	quit(0)
