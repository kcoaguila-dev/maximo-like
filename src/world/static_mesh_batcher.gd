class_name StaticMeshBatcher
extends RefCounted
## Runtime MultiMesh batching for static set dressing
## (2026-12-02 smoothness pass). The stage carries ~370
## dressing MeshInstance3Ds — KayKit fences, dungeon
## walls, rubble, candles — each its own draw call, and
## WebGL2 is draw-bound at spawn (~2,240 draws on web).
## Identical inert props are merged per zone into one
## MultiMeshInstance3D per (mesh, material, cast_shadow)
## group: ~320 props collapse into ~38 batches. Works on
## desktop too, so the headless gate exercises it.
##
## Collision is untouched: blockers are StaticBody3D
## SIBLINGS of the visuals, never their children, and
## originals are only hidden, never freed — every node
## path, test lookup and material stays where it was.
##
## A prop is batchable only when provably inert:
## - no script on it or on any ancestor up to its
##   Dressing root (scripted prefabs — braziers, chests,
##   switches — keep their own nodes and behaviour),
## - no children, no skin, no Skeleton3D ancestor,
## - a single-surface mesh and an opaque standard
##   material (or none): no shader materials, no alpha,
##   no per-instance transparency,
## - visible in the tree (an authored-hidden prop must
##   never pop into existence inside a batch).
## Groups of one are left exactly as authored.

static func batch_stage(stage_root: Node) -> Dictionary:
	var holder := Node3D.new()
	holder.name = "BatchedDressing"
	stage_root.add_child(holder)
	var inv: Transform3D = (stage_root as Node3D) \
			.global_transform.affine_inverse()
	var groups: Dictionary = {}
	for child in stage_root.get_children():
		if not child.name.begins_with("Zone"):
			continue
		var dressing := child.get_node_or_null("Dressing")
		if dressing != null:
			_collect(dressing, dressing, false, inv, groups)
	var batched := 0
	var made := 0
	for key in groups:
		var items: Array = groups[key]
		if items.size() < 2:
			continue
		_make_batch(holder, items, made)
		made += 1
		batched += items.size()
		for it in items:
			(it["mi"] as MeshInstance3D).visible = false
	return {"batched": batched, "batches": made}

static func _collect(n: Node, root_node: Node, blocked: bool,
		inv: Transform3D, groups: Dictionary) -> void:
	var here_blocked: bool = blocked or n.get_script() != null \
			or n is Skeleton3D
	if n is MeshInstance3D and n != root_node:
		_consider(n as MeshInstance3D, root_node,
				here_blocked, inv, groups)
	for c in n.get_children():
		_collect(c, root_node, here_blocked, inv, groups)

static func _consider(mi: MeshInstance3D, root_node: Node,
		blocked: bool, inv: Transform3D,
		groups: Dictionary) -> void:
	if blocked or mi.get_child_count() > 0:
		return
	if mi.skin != null or mi.mesh == null:
		return
	if mi.mesh.get_surface_count() != 1:
		return
	if not mi.is_visible_in_tree() or mi.transparency > 0.0:
		return
	var mat: Material = mi.get_active_material(0)
	if mat is ShaderMaterial:
		return
	if mat is StandardMaterial3D and (mat as StandardMaterial3D) \
			.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED:
		return
	var key := str(root_node.get_path()) + "|" \
			+ str(mi.mesh.get_rid().get_id()) + "|" \
			+ str(mat.get_rid().get_id() if mat != null else 0) \
			+ "|" + str(mi.cast_shadow)
	if not groups.has(key):
		groups[key] = []
	(groups[key] as Array).append({
		"mi": mi, "mesh": mi.mesh, "mat": mat,
		"shadow": mi.cast_shadow,
		"range": mi.visibility_range_end,
		"xf": inv * mi.global_transform})

static func _make_batch(holder: Node3D, items: Array,
		idx: int) -> void:
	var first: Dictionary = items[0]
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = first["mesh"]
	mm.instance_count = items.size()
	var aabb := AABB()
	for i in items.size():
		var it: Dictionary = items[i]
		mm.set_instance_transform(i, it["xf"])
		var ia: AABB = (it["xf"] as Transform3D) \
				* (it["mesh"] as Mesh).get_aabb()
		aabb = ia if i == 0 else aabb.merge(ia)
	var mmi := MultiMeshInstance3D.new()
	mmi.name = "Batch%02d" % idx
	mmi.multimesh = mm
	mmi.cast_shadow = first["shadow"]
	if first["mat"] != null:
		mmi.material_override = first["mat"]
	mmi.custom_aabb = aabb
	# Range culling only when the whole group agrees (the
	# web trim sets 52 m per small prop; a mixed group
	# keeps no range rather than popping a big piece).
	var r: float = first["range"]
	var uniform := true
	for it in items:
		if not is_equal_approx(float(it["range"]), r):
			uniform = false
	if uniform and r > 0.0:
		mmi.visibility_range_end = r
		mmi.visibility_range_fade_mode = \
			GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED
	holder.add_child(mmi)
