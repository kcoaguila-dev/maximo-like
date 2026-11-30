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

	# --- Audio overhaul: enemy hooks, heavy swing, dodge, BGM ---
	# Isolation (cf. the run_combat tennis flake): this section adds
	# awaited frames and moves the player, so run it invulnerable
	# and hand the player back home, grounded, afterwards — later
	# sections (loot fountain) depend on the world state.
	var p_home: Vector3 = p.global_position
	p.invuln_left = 999.0
	check(am.pool.size() == 14, "audio: SFX pool expanded to 14 players")
	var sk_j = load("res://src/entities/enemies/crypt_skeleton.tscn").instantiate()
	gym.add_child(sk_j)
	am.hook_enemy(sk_j)
	sk_j.attack_started.emit(0)
	check(am.cue_log.has("enemy_attack"), "audio: enemy attack_started plays enemy_attack")
	sk_j.died.emit(sk_j)
	check(am.cue_log.has("enemy_die"), "audio: enemy died plays enemy_die")
	sk_j.queue_free()
	var sp_j = load("res://src/entities/enemies/grave_spitter.tscn").instantiate()
	gym.add_child(sp_j)
	am.hook_enemy(sp_j)
	sp_j.spat.emit()
	check(am.cue_log.has("spitter_cast"), "audio: spitter spat plays spitter_cast")
	sp_j.queue_free()
	p.spin_slash_performed.emit(p.global_position)
	check(am.cue_log.has("heavy_swing"), "audio: spin slash plays heavy_swing")
	# Dodge whoosh via the manager's state polling.
	p.global_position = Vector3(0, 0.3, 2)
	p.velocity = Vector3.ZERO
	for i in 30:
		await physics_frame
		if p.is_on_floor() and p.fsm.current_name == "locomotion":
			break
	p.dodge_cooldown_left = 0.0
	p.do_dodge_press()
	for i in 12:
		await process_frame
		if am.cue_log.has("dodge"):
			break
	check(am.cue_log.has("dodge"), "audio: entering dodge state plays dodge whoosh")
	# BGM: the pack's 32 s stereo loop, forward-looping, ducks -6 dB.
	var bgm_stream: AudioStream = load("res://assets/audio/bgm_stage1.ogg")
	check(bgm_stream is AudioStreamOggVorbis, "bgm: bgm_stage1.ogg loads as Ogg Vorbis")
	check(bgm_stream.get_length() >= 30.0 and bgm_stream.get_length() <= 50.0,
			"bgm: loop length inside 32-48 s class (%.1f s)" % bgm_stream.get_length())
	check(am.bgm_player != null and am.bgm_player.stream == bgm_stream,
			"bgm: manager plays bgm_stage1.ogg")
	check((bgm_stream as AudioStreamOggVorbis).loop,
			"bgm: stream set to loop")
	GameSettings.bgm_volume = 0.75
	GameSettings.sfx_volume = 0.90
	am._process(0.5)
	var base_db: float = am.bgm_player.volume_db
	check(absf(base_db - linear_to_db(0.75)) < 0.4, "bgm: base volume follows GameSettings (75%)")
	paused = true
	for i in 4:
		am._process(0.25)
	check(absf(am.bgm_player.volume_db - (base_db - 6.0)) < 0.4, "bgm: ducks -6 dB while paused")
	paused = false
	GameSettings.bgm_volume = 0.5
	GameSettings.sfx_volume = 0.25
	am._process(0.5)
	check(absf(am.bgm_player.volume_db - linear_to_db(0.5)) < 0.4, "settings: BGM slider applies to bgm_player")
	check(absf(am.pool[0].volume_db - linear_to_db(0.25)) < 0.4, "settings: SFX slider applies to the pool")
	GameSettings.bgm_volume = 0.75
	GameSettings.sfx_volume = 0.90
	am._process(0.016)
	p.global_position = p_home
	p.velocity = Vector3.ZERO
	for i in 30:
		await physics_frame
		if p.is_on_floor() and p.fsm.current_name == "locomotion":
			break
	p.invuln_left = 0.0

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

	# --- Toasts, HUD relic/lives mirror & voice barks ------------
	var hud_j = gym.get_node("HUD")
	p.grant_relic("quake_plunge")
	check(hud_j.banner_title.visible and hud_j.banner_title.text == "QUAKE PLUNGE" and hud_j.banner_sub.text.contains("SHOCKWAVE"), "banner: relic grant names the effect, not just the relic")
	check(hud_j.art.relics.has("quake_plunge"), "hud art: relic badge listed")
	# Persistent relic visuals: the gear itself must change.
	var leg_l: MeshInstance3D = PlayerRelics._find_mesh(p.body_pivot.get_node("Visual"), "Knight_LegLeft")
	check(leg_l != null and (leg_l.get_active_material(0) as StandardMaterial3D).emission_enabled, "relic visual: quake gilds the legs")
	p.grant_relic("flameblade")
	# Phase A: relic visuals target the VISIBLE bone-follow
	# meshes (SwordMesh / ShieldMesh), not the hidden KayKit
	# weapons hero_anim hides - the old lookups read dead gear.
	var sword_j: MeshInstance3D = null
	for n in p.body_pivot.get_node("Visual/SwordMesh").find_children("", "MeshInstance3D", true, false):
		sword_j = n
		break
	var sword_mat = sword_j.get_active_material(0) as StandardMaterial3D if sword_j != null else null
	check(sword_mat != null and sword_mat.emission_enabled, "relic visual: flameblade fires the sword")
	check(p.body_pivot.get_node("Visual/SwordMesh").get_node_or_null("FlameEmbers") != null, "relic visual: flameblade sheds embers")
	p.grant_relic("storm_boomerang")
	var shield_j: MeshInstance3D = null
	for n in p.body_pivot.get_node("Visual/ShieldMesh").find_children("", "MeshInstance3D", true, false):
		shield_j = n
		break
	var shield_mat = shield_j.get_active_material(0) as StandardMaterial3D if shield_j != null else null
	check(shield_mat != null and shield_mat.emission_enabled, "relic visual: storm charges the shield")
	check(hud_j.art.lives == p.lives, "hud art: lives mirror the player")
	am.cue_log.clear()
	p.spin_slash_performed.emit(p.global_position)
	check(am.cue_log.has("hero_heavy"), "bark: spin-slash shouts hero_heavy")
	var wsk = load("res://src/entities/enemies/crypt_skeleton.tscn").instantiate()
	root.add_child(wsk)
	am.hook_enemy(wsk)
	wsk.attack_started.emit(0)
	check(am.cue_log.has("skel_attack"), "bark: skeleton attack snarls skel_attack")
	wsk.queue_free()
	var wwd = load("res://src/entities/enemies/bell_tower_warden.tscn").instantiate()
	root.add_child(wwd)
	am.hook_enemy(wwd)
	wwd.attack_started.emit(1)
	check(am.cue_log.has("warden_roar"), "bark: warden slam telegraph roars")
	wwd.queue_free()
	# The four formerly silent headline verbs now speak.
	am.cue_log.clear()
	p.storm_arc.emit(Vector3.ZERO, Vector3.ONE)
	check(am.cue_log.has("zap"), "audio: storm chain crackles (zap cue)")
	am.cue_log.clear()
	p.quake_performed.emit(p.global_position)
	check(am.cue_log.has("warden_slam"), "audio: quake plunge slams (warden_slam cue)")
	am.cue_log.clear()
	p.set_checkpoint(p.global_position)
	check(am.cue_log.has("armor_upgrade"), "audio: checkpoint set chimes (armor_upgrade cue)")
	am.cue_log.clear()
	p.game_over.emit()
	check(am.cue_log.has("bell_chime"), "audio: game over tolls the low bell")

	print("---")
	print(total, " checks, ", failures, " failures")
	if failures == 0:
		print("ALL JUICE TESTS PASSED")
		quit(0)
	else:
		print("JUICE TESTS FAILED")
		quit(1)
