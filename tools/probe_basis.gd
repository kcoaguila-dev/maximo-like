extends SceneTree
## Settle the basis-convention question: compare (a) a node whose
## rotation.y is set directly, (b) a node given the exact basis the
## Python generator emits for the same yaw.
## godot --headless --path . --script res://tools/probe_basis.gd

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var yaw: float = 2.622  # deck S1 yaw from the generator
	var a := Node3D.new()
	root.add_child(a)
	a.rotation.y = yaw
	await process_frame
	print("PROBE direct rotation.y=", snappedf(rad_to_deg(a.rotation.y), 1),
		" fwd=", a.global_transform.basis.z.normalized())
	# Generator _basis(yaw) columns for pitch=roll=0:
	# X=(cos,0,-sin) Y=(0,1,0) Z=(sin,0,cos)
	var b := Node3D.new()
	root.add_child(b)
	var cy: float = cos(yaw)
	var sy: float = sin(yaw)
	b.transform = Transform3D(
		Vector3(cy, 0, -sy), Vector3(0, 1, 0), Vector3(sy, 0, cy), Vector3.ZERO)
	await process_frame
	print("PROBE genbasis rotation.y=", snappedf(rad_to_deg(b.rotation.y), 1),
		" fwd=", b.global_transform.basis.z.normalized())
	quit()
