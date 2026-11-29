extends SceneTree
## Local playtest capture (not shipped gameplay code): renders Stage 1 for
## real under a virtual display, drives the player with the public test API,
## and saves viewport screenshots so a human/agent can actually SEE the game.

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
	rig.yaw = -PI / 2.0
	rig.pitch = -0.32  # sign flipped with the 700fd82 camera fix
	for i in 60:
		await physics_frame
	await shot("01_spawn")
	# Run east into Arena 1 and fight the first skeleton up close.
	p.set_move(Vector2(0, -1))
	for i in 150:
		await physics_frame
	p.set_move(Vector2.ZERO)
	var skel = stage.get_node("Skeleton1")
	if is_instance_valid(skel):
		p.global_position = skel.global_position + Vector3(-1.4, 0.1, 0)
		var d: Vector3 = skel.global_position - p.global_position
		p.get_node("BodyPivot").rotation.y = atan2(-d.x, -d.z)
		rig.yaw = atan2(-d.x, -d.z) + PI
		p.do_attack_press()
		for i in 12:
			await physics_frame
	await shot("02_arena1_fight")
	# Gold armor shot (spirit reforge endgame look).
	p.armor.tier = 3
	p.armor_changed.emit(3, p.armor.hp(p.cfg))
	for i in 10:
		await physics_frame
	await shot("03_gold_armor")
	print("CAPTURE DONE")
	quit(0)
