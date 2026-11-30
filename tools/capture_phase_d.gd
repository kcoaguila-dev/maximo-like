extends SceneTree
## Phase D capture pass v2: everything staged in the Stage 1
## courtyard (open, flat, known-good framing) with fresh frozen
## skeletons and deterministic triggers; the bog uses a free
## camera. Run under a virtual display:
##   xvfb-run godot --path . --rendering-driver opengl3 \
##     --script res://tools/capture_phase_d.gd

var stage: Node
var p: Node
var rig: Node

func _initialize() -> void:
	_run.call_deferred()

func shot(name: String) -> void:
	await process_frame
	await process_frame
	var img: Image = root.get_texture().get_image()
	img.save_png("res://playtest_shots/" + name + ".png")
	print("SHOT ", name, " ", img.get_size())

func face(target_pos: Vector3) -> void:
	var d: Vector3 = target_pos - p.global_position
	var yaw: float = atan2(-d.x, -d.z)
	p.get_node("BodyPivot").rotation.y = yaw
	rig.yaw = yaw

func fresh_skeleton(at: Vector3) -> Node:
	var s: Node = load("res://src/entities/enemies/crypt_skeleton.tscn").instantiate()
	stage.add_child(s)
	s.global_position = at
	s.set_physics_process(false)
	return s

func _run() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://playtest_shots"))
	stage = load("res://src/world/stages/stage_01_graveyard.tscn").instantiate()
	root.add_child(stage)
	p = stage.get_node("Player")
	p.input_locked_for_test = true
	p.invuln_left = 999.0
	rig = p.get_node("CameraRig")
	for e in get_nodes_in_group("enemies"):
		e.set_physics_process(false)
	p.get_node("CameraRig/SpringArm3D/Shake/Camera3D").current = true
	for i in 40:
		await physics_frame
	var home: Vector3 = p.global_position
	print("home: ", home)
	var cam0: Camera3D = rig.get_node("SpringArm3D/Shake/Camera3D")
	var vd: Vector3 = home - cam0.global_position
	vd.y = 0.0
	vd = vd.normalized()
	var side: Vector3 = Vector3(-vd.z, 0, vd.x)
	print("view dir: ", vd)
	# Relics up front; wait out the grant/synergy banners.
	p.grant_relic("flameblade")
	p.grant_relic("storm_boomerang")
	p.grant_relic("quake_plunge")
	for i in 200:
		await physics_frame

	# (a) Slash arc: the swing signal itself drives the VFX.
	# Near-frozen time so the 0.14 s arc survives until the
	# frame is actually rendered at capture frame rates.
	var cs = fresh_skeleton(home + vd * 2.2)
	# Pivot only — NOT face(): swinging the rig yaw here kept
	# compressing the spring against the courtyard walls and
	# hero-fading the knight out of his own capture.
	p.get_node("BodyPivot").rotation.y = atan2(-vd.x, -vd.z)
	Engine.time_scale = 0.02
	p.swing_performed.emit(0)
	await shot("pd_a_slash_arc")
	Engine.time_scale = 1.0

	# (b) Impact flash: a real Flameblade hit at 1.5 m.
	cs.global_position = home + vd * 1.5 + side * 0.8
	face(cs.global_position)
	var hp0: int = cs.hp
	p.perform_swing_hit()
	print("flame hit: skel hp ", hp0, " -> ", cs.hp)
	await shot("pd_b_impact_flash")
	for i in 15:
		await physics_frame

	# (c) Gothic reticle over a locked target at 3.2 m.
	cs.global_position = home + vd * 3.2
	face(cs.global_position)
	rig.lock_target = cs
	for i in 15:
		await physics_frame
	await shot("pd_c_reticle")
	rig.lock_target = null
	cs.queue_free()

	# (e2) Telegraph tint: a live skeleton winds up on the
	# invulnerable knight; catch the glint mid-windup.
	var cs2 = fresh_skeleton(home + Vector3(0, 0, -1.2))
	face(cs2.global_position)
	cs2.set_physics_process(true)
	cs2.cooldown = 0.0
	var caught: bool = false
	for i in 300:
		await physics_frame
		if cs2.windup > 0.05:
			caught = true
			break
	print("telegraph caught: ", caught, " windup=", cs2.windup, " dist=", cs2.global_position.distance_to(p.global_position), " has_player=", cs2.player != null)
	await shot("pd_e2_telegraph")
	cs2.queue_free()

	# (e1) BlobShadow ring mid-plunge (amber, tightened).
	rig.pitch = -0.5
	p.global_position = home + Vector3(0, 4.2, 0)
	p.velocity = Vector3.ZERO
	for i in 2:
		await physics_frame
	p.do_plunge_press()
	for i in 6:
		await physics_frame
	print("blob shot fsm: ", p.fsm.current_name)
	await shot("pd_e1_blob_ring")
	for i in 60:
		await physics_frame
		if p.is_on_floor():
			break
	rig.pitch = -0.16

	# (e4) Armor-strip shards.
	p.armor_changed.emit(3, 3)
	p.armor_changed.emit(2, 2)
	for i in 6:
		await physics_frame
	await shot("pd_e4_armor_shards")

	# (e3) 1 HP crimson vignette — must frame the whole screen.
	p.armor.tier = ArmorState.Tier.BOXERS
	p.armor_changed.emit(1, 1)
	for i in 30:
		await physics_frame
	await shot("pd_e3_vignette")
	p.armor.tier = ArmorState.Tier.SILVER
	p.armor_changed.emit(2, 2)

	# (e5) Ignited disc: flameblade + storm throws burn.
	face(home + Vector3(-6, 0, 0))
	p.throw_charges = 3.0
	p.repair_shield()
	for i in 10:
		await physics_frame
	p.try_throw_shield()
	for i in 8:
		await physics_frame
	await shot("pd_e5_ignited_disc")
	for i in 90:
		await physics_frame

	# (e6) Cinder Quake: plunge onto a fresh skeleton leaves
	# the burning ring.
	var cs3 = fresh_skeleton(home + Vector3(2.5, 0, -2.5))
	rig.pitch = -0.42
	p.global_position = cs3.global_position + Vector3(0, 1.6, 0)
	p.velocity = Vector3.ZERO
	await physics_frame
	p.plunge_strike()
	for i in 12:
		await physics_frame
	face(cs3.global_position + Vector3(0, 0, 3))
	await shot("pd_e6_cinder_quake")
	rig.pitch = -0.16

	# (d) Bog mist from a free camera above the causeway.
	var cam := Camera3D.new()
	stage.add_child(cam)
	cam.global_position = Vector3(-13, 5.0, -9)
	cam.look_at(Vector3(-4, -0.8, -20), Vector3.UP)
	cam.current = true
	for i in 10:
		await physics_frame
	await shot("pd_d_bog_mist")
	# Control frame for a pixel diff: same framing, mist hidden
	# — proves the quads actually render (they are subtle).
	stage.get_node("BogMist").visible = false
	await shot("pd_d_bog_nomist")
	quit(0)
