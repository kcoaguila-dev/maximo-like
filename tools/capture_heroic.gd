extends SceneTree
## Heroic-framing verification capture: uses the CameraRig's TUNING
## defaults untouched (pitch/distance/pivot from config/tuning.tres) —
## no per-shot overrides — so the screenshots show the real framing.

func _initialize() -> void:
	_run.call_deferred()

func shot(name: String) -> void:
	await process_frame
	await process_frame
	var img: Image = root.get_texture().get_image()
	img.save_png("res://playtest_shots/" + name + ".png")
	print("SHOT ", name, " ", img.get_size())

func _run() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://playtest_shots"))
	var stage: Node = load("res://src/world/stages/stage_01_graveyard.tscn").instantiate()
	root.add_child(stage)
	var p = stage.get_node("Player")
	p.input_locked_for_test = true
	p.get_node("CameraRig/SpringArm3D/Shake/Camera3D").current = true
	var rig = p.get_node("CameraRig")
	rig.yaw = -PI / 2.0  # face east down the courtyard path; pitch stays tuned
	for i in 60:
		await physics_frame
	await shot("heroic_01_spawn")
	# Meadow overlook view: stand on the meadow floor looking south-east
	# toward the Z4/Z5 sightline the new ridges should be masking.
	p.global_position = Vector3(19, 0.3, 2)
	p.velocity = Vector3.ZERO
	rig.yaw = PI  # look south across the meadow toward the ridge line
	for i in 45:
		await physics_frame
	await shot("heroic_02_meadow_sightline")
	quit(0)
