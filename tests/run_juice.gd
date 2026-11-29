extends SceneTree
## Phase 5 juice checks: procedural SFX validity, AudioManager signal
## wiring in headless mode, camera trauma shake decay/reset, CombatVfx
## spawn-and-free lifecycle, Warden slam signal. Exits 0 only if all pass.

var failures: int = 0
var total: int = 0

func check(cond: bool, name: String) -> void:
	total += 1
	if cond:
		print("PASS ", name)
	else:
		failures += 1
		print("FAIL ", name)

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	# --- SfxSynth: every cue builds a valid, non-empty WAV stream ---
	var Synth = load("res://src/audio/sfx_synth.gd")
	for cue in Synth.cue_names():
		var s: AudioStreamWAV = Synth.build(cue)
		check(s != null and s.data.size() > 2000 and s.mix_rate == 22050, "synth cue valid: " + cue)
	var bad: AudioStreamWAV = Synth.build("no_such_cue")
	check(bad != null and bad.data.size() > 0, "synth unknown cue still returns a stream (fail-soft)")

	# --- Gym: AudioManager + CombatVfx + rig are wired ---
	var gym: Node = load("res://src/world/stages/greybox_gym.tscn").instantiate()
	root.add_child(gym)
	for i in 5:
		await physics_frame
	var p = gym.get_node("Player")
	var am = gym.get_node("AudioManager")
	var vfx = gym.get_node("CombatVfx")
	check(am != null and vfx != null, "gym has AudioManager and CombatVfx")
	check(am.streams.size() == Synth.cue_names().size(), "audio manager built all cue streams")
	p.swing_performed.emit(1)
	check(am.last_cue == "swing", "audio: swing signal plays swing cue")
	p.hit_landed.emit(p.global_position, true, false)
	check(am.last_cue == "hit_heavy", "audio: heavy hit plays hit_heavy")
	p.hit_landed.emit(p.global_position, false, false)
	check(am.last_cue == "hit_bone", "audio: light hit plays hit_bone")
	p.shield_blocked.emit(p.global_position, false)
	check(am.last_cue == "shield_clang", "audio: block plays shield_clang")
	p.shield_blocked.emit(p.global_position, true)
	check(am.last_cue == "shield_break", "audio: broken shield plays shield_break")
	p.shield_thrown.emit()
	check(am.last_cue == "shield_throw", "audio: shield throw plays shield_throw cue")
	var pool_has_stream: bool = false
	for pl in am.pool:
		if pl.stream != null:
			pool_has_stream = true
	check(pool_has_stream, "audio pool players received streams in headless mode")

	# --- Ambience: seamless looping procedural track + pickup cue ---
	var amb: AudioStreamWAV = Synth.build_ambience()
	check(amb != null and amb.loop_mode == AudioStreamWAV.LOOP_FORWARD and amb.data.size() > 200000, "ambience builds as a 5 s forward-looping WAV")
	check(am.ambience_player != null and am.ambience_player.stream != null, "audio manager autoplays ambience (override or synth)")
	check(Synth.cue_names().has("pickup"), "pickup cue registered")

	# --- Camera trauma shake: rises, decays, camera offset resets ---
	var rig = gym.get_node("Player/CameraRig")
	var cam: Camera3D = gym.get_node("Player/CameraRig/SpringArm3D/Shake/Camera3D")
	rig.add_shake(0.6)
	check(rig.trauma > 0.55, "add_shake raises trauma")
	rig.add_shake(0.9)
	check(rig.trauma <= 1.0, "trauma clamps at 1.0")
	for i in 150:
		await physics_frame
	check(rig.trauma == 0.0, "trauma decays back to 0")
	check(cam.position == Vector3.ZERO, "camera offset restored to ZERO after shake")

	# --- CombatVfx lifecycle: spawns on signals, frees after lifetime ---
	var base_children: int = vfx.get_child_count()
	p.hit_landed.emit(p.global_position + Vector3(0, 1, 0), false, false)
	check(vfx.get_child_count() > base_children, "vfx spawns hit sparks on hit_landed")
	p.swing_performed.emit(0)
	check(vfx.get_child_count() > base_children + 6, "vfx spawns slash arc on swing")
	for i in 60:
		await physics_frame
	check(vfx.get_child_count() == base_children, "vfx nodes freed after lifetime (no leaks)")

	# --- LootOrb: pops, magnet-tracks the player, frees cleanly ---
	var orb = LootOrb.new()
	vfx.add_child(orb)
	orb.setup("gold", p.global_position + Vector3(4, 0, 0), p.global_position.y, p)
	var orb_from: Vector3 = orb.global_position
	for i in 30:
		await physics_frame
	check(is_instance_valid(orb) and orb.global_position != orb_from, "loot orb pops and moves")
	var orb_freed: bool = false
	for i in 400:
		await physics_frame
		if not is_instance_valid(orb):
			orb_freed = true
			break
	check(orb_freed, "loot orb magnet-vacuums into the player and frees")

	# --- Loot fountain on enemy death (gym skeleton), no leaked orbs ---
	var skel = gym.get_node("Skeleton")
	skel.take_hit(999, p.global_position)
	await physics_frame
	await physics_frame
	var orbs_up: int = 0
	for c in vfx.get_children():
		if c is LootOrb:
			orbs_up += 1
	check(orbs_up >= 5, "enemy death spawns a loot fountain (gold + spirit orbs)")
	for i in 400:
		await physics_frame
	var orbs_left: int = 0
	for c in vfx.get_children():
		if c is LootOrb:
			orbs_left += 1
	check(orbs_left == 0, "loot orbs all vacuumed up (no leaks)")

	# --- Warden slam signal ---
	var warden: Node = load("res://src/entities/enemies/bell_tower_warden.tscn").instantiate()
	root.add_child(warden)
	var slam_flag: Array = [false]
	warden.slam_impacted.connect(func(_pos: Vector3) -> void: slam_flag[0] = true)
	warden.on_strike(2.0)
	check(slam_flag[0], "warden on_strike emits slam_impacted")

	print("---")
	print(total, " checks, ", failures, " failures")
	if failures == 0:
		print("ALL JUICE TESTS PASSED")
		quit(0)
	else:
		print("JUICE TESTS FAILED")
		quit(1)
