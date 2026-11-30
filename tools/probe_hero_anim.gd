extends SceneTree
## Verify hero_anim binds every FSM state to a real Knight clip and
## the tier tints + shield toggle behave. Prints PROBE lines only.

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var gym: Node = load("res://src/world/stages/greybox_gym.tscn").instantiate()
	root.add_child(gym)
	var p = gym.get_node("Player")
	p.input_locked_for_test = true
	for i in 10:
		await physics_frame
	var ha: Node = p.get_node("HeroAnim")
	var ap: AnimationPlayer = p.get_node("BodyPivot/Visual/Knight/AnimationPlayer")
	var cases: Array = [
		["locomotion", "Idle"], ["guard", "Blocking"], ["melee", "1H_Melee_Attack_Chop"],
		["dodge", "Dodge_Forward"], ["hurt", "Hit_A"], ["plunge", "1H_Melee_Attack_Stab"],
		["aerial", "Jump_Idle"]]
	for c in cases:
		p.fsm.current_name = c[0]
		if c[0] == "aerial":
			p.velocity = Vector3(0, -3, 0)
		ha._process(0.016)
		print("PROBE state=", c[0], " want=", c[1], " playing=", ap.current_animation,
			" ok=", ap.current_animation == c[1] and ap.has_animation(c[1]))
	p.fsm.current_name = "locomotion"
	p.velocity = Vector3.ZERO
	for tier in [3, 2, 1]:
		p.armor.tier = tier
		p.armor_changed.emit(tier, tier)
		await process_frame
		var body: MeshInstance3D = p.get_node("BodyPivot/Visual/Knight/Rig/Skeleton3D/Knight_Body")
		var m := body.material_override as StandardMaterial3D
		print("PROBE tier=", tier, " tint=", m.albedo_color if m else Color.BLACK)
	p.shield_broken = true
	p._refresh_visual()
	print("PROBE shield hidden=", not p.get_node("BodyPivot/Visual/ShieldMesh").visible)
	var core: MeshInstance3D = p.get_node("BodyPivot/Visual/BoxersSet/EmberCore")
	print("PROBE core parent visible=", p.get_node("BodyPivot/Visual/BoxersSet").visible,
		" core global y=", snappedf(core.global_position.y, 0.01))
	quit(0)
