extends Node
## KayKit Knight driver: FSM -> clip mapping with crossfades, a
## one-shot "forced clip" channel for event moves (spin slash, shield
## throw, parry/block reactions, air slash, landing, death), 3-tier
## armor tints on armor_changed, sword/shield/core bone-follow, Ember
## Core pulse at 1 HP. Visual only — never mutates gameplay.

const RIM := preload("res://assets/rim_material.tres")
const HIDE_ATTACH: Array = ["1H_Sword", "2H_Sword", "1H_Sword_Offhand", "Badge_Shield", "Round_Shield", "Spike_Shield", "Rectangle_Shield"]
const BODY_MESHES: Array = ["Knight_Body", "Knight_Head", "Knight_ArmLeft", "Knight_ArmRight", "Knight_LegLeft", "Knight_LegRight"]
const COMBO_CLIPS: Array = ["1H_Melee_Attack_Slice_Horizontal",
		"1H_Melee_Attack_Slice_Diagonal", "2H_Melee_Attack_Chop"]

var player: PlayerController
var ap: AnimationPlayer
var skel: Skeleton3D
var knight: Node3D
var sword_mesh: Node3D
var shield_mesh: Node3D
var soul_mesh: Node3D
var _soul_equipped_seen: String = ""
var core: MeshInstance3D
var core_mat: StandardMaterial3D
var tinted: Array = []
var bone_sword: int = -1
var bone_shield: int = -1
var bone_chest: int = -1
var _flame: CPUParticles3D = null
var tex: Texture2D
var current: String = ""
var last_state: String = ""
var last_combo: int = -1
var time: float = 0.0
var forced: String = ""
var forced_left: float = 0.0
var forced_speed: float = 1.0
var dodge_clip: String = "Dodge_Forward"
var hurt_clip: String = "Hit_A"
var _hurt_flip: bool = false
var _fall_min: float = 0.0

func _ready() -> void:
	player = get_parent() as PlayerController
	knight = player.get_node("BodyPivot/Visual/Knight") as Node3D
	ap = knight.get_node("AnimationPlayer") as AnimationPlayer
	skel = knight.get_node("Rig/Skeleton3D") as Skeleton3D
	for n in HIDE_ATTACH:
		var a: Node = skel.get_node_or_null(n)
		if a != null:
			(a as Node3D).visible = false
	bone_sword = skel.find_bone("1H_Sword")
	bone_shield = skel.find_bone("Rectangle_Shield")
	bone_chest = skel.find_bone("chest")
	sword_mesh = player.get_node("BodyPivot/Visual/SwordMesh") as Node3D
	shield_mesh = player.get_node("BodyPivot/Visual/ShieldMesh") as Node3D
	soul_mesh = player.get_node_or_null("BodyPivot/Visual/SoulSwordMesh") as Node3D
	core = player.get_node("BodyPivot/Visual/BoxersSet/EmberCore") as MeshInstance3D
	core_mat = core.material_override as StandardMaterial3D
	tex = load("res://assets/packs/hero/knight_texture.png") as Texture2D
	for n in BODY_MESHES:
		tinted.append(knight.find_child(n))
	var helm: Node = skel.get_node_or_null("Knight_Helmet")
	if helm != null and helm.get_child_count() > 0:
		tinted.append(helm.get_child(0))
	player.armor_changed.connect(func(_t: int, _h: int) -> void: _apply_tier())
	# Event one-shots: signals up, visuals only. These used to
	# live inside _ignite_sword(), so every one of them (spin,
	# throw, parry, block, air slash, death) was silently
	# unwired until the Flameblade dropped - Phase A fix.
	player.spin_slash_performed.connect(func(_p: Vector3) -> void: _force("2H_Melee_Attack_Spin", 0.55, 2.5))
	player.shield_thrown.connect(func() -> void: _force("Throw", 0.4, 2.2))
	player.parry_landed.connect(func(_p: Vector3) -> void: _force("Block_Attack", 0.35, 2.5))
	player.shield_blocked.connect(func(_p: Vector3, _b: bool) -> void: _force("Block_Hit", 0.25, 2.0))
	player.swing_performed.connect(func(_s: int) -> void:
		if not player.is_on_floor():
			_force("1H_Melee_Attack_Slice_Diagonal", 0.35, 2.2))
	player.died.connect(func() -> void: _force("Death_A", 0.9))
	player.mantle_landed.connect(func(_p: Vector3) -> void: _force("Jump_Land", 0.22, 1.6))
	_apply_tier()
	_play("Idle")
	player.relic_acquired.connect(func(id: String) -> void:
		if id == RelicState.FLAMEBLADE:
			_ignite_sword())
	if player.relics != null and player.relics.has(RelicState.FLAMEBLADE):
		_ignite_sword()

## Flameblade ignition: warm emissive blade + a small flickering
## flame particle trail glued to the sword (local coords, so the
## flames follow every swing). One-way — relics are never lost.
func _ignite_sword() -> void:
	if _flame != null or sword_mesh == null:
		return
	for mi in sword_mesh.find_children("", "MeshInstance3D", true, false):
		var src: Material = mi.get_active_material(0)
		if src is StandardMaterial3D:
			var dup: StandardMaterial3D = src.duplicate()
			dup.emission_enabled = true
			dup.emission = Color(1.0, 0.45, 0.10)
			dup.emission_energy_multiplier = 1.5
			mi.material_override = dup
	# PlayerRelics may already have hung its FlameEmbers on the
	# SwordMesh - one particle system per sword, never two.
	for c in sword_mesh.get_children():
		if c is CPUParticles3D:
			return
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_texture = load("res://assets/textures/flame_soft.png")
	mat.albedo_color = Color(1.0, 0.85, 0.6, 0.85)
	var quad := QuadMesh.new()
	quad.size = Vector2(0.13, 0.13)
	quad.material = mat
	_flame = CPUParticles3D.new()
	# One name for the sword flame, whoever hangs it: PlayerRelics
	# looks for "FlameEmbers" before adding its own (Phase A).
	_flame.name = "FlameEmbers"
	_flame.amount = 12
	_flame.lifetime = 0.38
	_flame.local_coords = true
	_flame.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	_flame.emission_box_extents = Vector3(0.02, 0.30, 0.02)
	_flame.direction = Vector3(0, 1, 0)
	_flame.spread = 16.0
	_flame.gravity = Vector3(0, 0.4, 0)
	_flame.initial_velocity_min = 0.2
	_flame.initial_velocity_max = 0.45
	_flame.mesh = quad
	sword_mesh.add_child(_flame)
	_flame.position = Vector3(0, 0.38, 0)

## Soul Weapon carry (Part 1): the dormant blade rides the
## chest bone across the knight's back; drawn (or mid-draw) it
## follows the sword hand and the plain 1H sword hides. The
## Soul Greatsword wears a spectral cyan-amber emission; the
## Iron Bastard stays plain steel. A soul flare particle burst
## rides the blade for exactly the draw state's duration.
var _soul_flare: CPUParticles3D = null

var SOUL_BACK_OFFSET := Transform3D(
		Basis.from_euler(Vector3(2.2, 0.0, -0.9)), Vector3(-0.02, 0.10, 0.33))

func _build_soul_flare() -> void:
	if soul_mesh == null or _soul_flare != null:
		return
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_texture = load("res://assets/textures/flame_soft.png")
	mat.albedo_color = Color(0.55, 0.90, 1.0, 0.85)
	var quad := QuadMesh.new()
	quad.size = Vector2(0.15, 0.15)
	quad.material = mat
	_soul_flare = CPUParticles3D.new()
	_soul_flare.name = "SoulFlare"
	_soul_flare.amount = 16
	_soul_flare.lifetime = 0.4
	_soul_flare.local_coords = true
	_soul_flare.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	_soul_flare.emission_box_extents = Vector3(0.03, 0.4, 0.03)
	_soul_flare.direction = Vector3(0, 1, 0)
	_soul_flare.spread = 20.0
	_soul_flare.gravity = Vector3(0, 0.5, 0)
	_soul_flare.initial_velocity_min = 0.25
	_soul_flare.initial_velocity_max = 0.55
	_soul_flare.mesh = quad
	_soul_flare.emitting = false
	soul_mesh.add_child(_soul_flare)
	_soul_flare.position = Vector3(0, 0.4, 0)

func _apply_soul_material() -> void:
	if soul_mesh == null or player.arsenal == null:
		return
	var id: String = player.arsenal.equipped
	if id == _soul_equipped_seen:
		return
	_soul_equipped_seen = id
	for mi in soul_mesh.find_children("", "MeshInstance3D", true, false):
		if id == ArsenalState.SOUL_GREATSWORD:
			var src: Material = mi.get_active_material(0)
			if src is StandardMaterial3D:
				var dup: StandardMaterial3D = src.duplicate()
				dup.albedo_color = Color(1.0, 0.88, 0.62)
				dup.emission_enabled = true
				dup.emission = Color(0.45, 0.85, 1.0)
				dup.emission_energy_multiplier = 1.8
				mi.material_override = dup
		else:
			mi.material_override = null

func _follow_soul_weapon(st: String) -> void:
	if soul_mesh == null:
		return
	_apply_soul_material()
	_build_soul_flare()
	var drawn: bool = player.soul_weapon_active or st == "draw_soul_weapon"
	if drawn:
		_follow(soul_mesh, bone_sword, Transform3D.IDENTITY)
		if sword_mesh != null:
			sword_mesh.visible = false
	else:
		_follow(soul_mesh, bone_chest, SOUL_BACK_OFFSET)
		if sword_mesh != null:
			sword_mesh.visible = true
	if _soul_flare != null:
		_soul_flare.emitting = st == "draw_soul_weapon"

func _apply_tier() -> void:
	if player.armor == null:
		return
	var tint := Color(1, 1, 1)
	var metal := 0.25
	match player.armor.tier:
		ArmorState.Tier.GOLD:
			tint = Color(1.0, 0.80, 0.38)
			metal = 0.65
		ArmorState.Tier.SILVER:
			tint = Color(0.96, 0.99, 1.06)
			metal = 0.45
		_:
			tint = Color(0.30, 0.245, 0.22)
			metal = 0.1
	var m := StandardMaterial3D.new()
	m.albedo_texture = tex
	m.albedo_color = tint
	m.metallic = metal
	m.roughness = 0.42
	# Preserve the Fresnel rim overlay - replacing the override
	# with a bare material used to strip it on every tier change.
	m.next_pass = RIM
	for mi in tinted:
		(mi as MeshInstance3D).material_override = m
	# The fresh tier material also erases relic tints living on
	# tinted meshes (Quake legs above all) - re-apply them.
	PlayerRelics.apply_visuals(player)

func _follow(node: Node3D, bone: int, offset: Transform3D) -> void:
	if bone >= 0:
		node.global_transform = skel.global_transform * skel.get_bone_global_pose(bone) * offset

func _play(clip: String) -> void:
	if clip == "" or not ap.has_animation(clip):
		return
	ap.play(clip, 0.12)
	ap.speed_scale = 1.0
	current = clip

## Timed play (0.04 s blend): the WHOLE clip is squeezed into
## `duration` seconds, so a 1.0-1.4 s KayKit swing completes its
## full arc (windup -> apex at the hit frame -> follow-through)
## inside the gameplay window instead of dying mid-windup at 1.0x.
func _play_timed(clip: String, duration: float, sp_min: float, sp_max: float, blend: float = 0.04) -> void:
	if clip == "" or not ap.has_animation(clip):
		return
	ap.play(clip, blend)
	ap.speed_scale = clampf(ap.get_animation(clip).length / duration, sp_min, sp_max)
	current = clip

## Fixed-speed one-shot (spin / throw / parry / block): razor-sharp.
func _play_fast(clip: String, speed: float) -> void:
	if clip == "" or not ap.has_animation(clip):
		return
	ap.play(clip, 0.04)
	ap.speed_scale = speed
	current = clip

func _force(clip: String, dur: float, speed: float = 1.0) -> void:
	if ap != null and ap.has_animation(clip):
		forced = clip
		forced_left = dur
		forced_speed = speed

func _state() -> String:
	return player.fsm.current_name if player.fsm != null else "locomotion"

## Dodge direction from the wish input relative to the hero's facing.
func _dodge_dir_clip() -> String:
	var wish: Vector3 = player.rig.wish_direction(player.move_input) if player.rig else Vector3.ZERO
	if wish.length() < 0.2:
		return "Dodge_Forward"
	var fwd: Vector3 = -player.body_pivot.global_transform.basis.z
	fwd.y = 0.0
	fwd = fwd.normalized()
	var side: float = fwd.cross(wish).y
	var along: float = fwd.dot(wish)
	if along > 0.5:
		return "Dodge_Forward"
	if along < -0.5:
		return "Dodge_Backward"
	return "Dodge_Right" if side < 0.0 else "Dodge_Left"

func _desired() -> String:
	match _state():
		"hurt":
			return hurt_clip
		"dodge":
			return dodge_clip
		"melee":
			return COMBO_CLIPS[clampi(player.combo_step, 0, 2)]
		"heavy_chop":
			return "2H_Melee_Attack_Chop"
		"draw_soul_weapon":
			return "2H_Melee_Attack_Chop"
		"soul_swing":
			return "2H_Melee_Attack_Chop"
		"plunge":
			return "1H_Melee_Attack_Stab"
		"guard":
			return "Blocking"
		"aerial":
			return "Jump_Full_Short" if player.velocity.y > 0.5 else "Jump_Idle"
		"mantle":
			return "Jump_Idle"
		_:
			var h := Vector2(player.velocity.x, player.velocity.z).length()
			return "Running_A" if h > 0.6 else "Idle"

func _process(delta: float) -> void:
	time += delta
	var st: String = _state()
	# Plunge pose: pitch the whole rig so the blade points straight
	# down at the ground (Maximo's down-strike); eases back on exit.
	var target_pitch: float = -1.15 if st == "plunge" else 0.0
	knight.rotation.x = move_toward(knight.rotation.x, target_pitch, delta * 9.0)
	_follow(sword_mesh, bone_sword, Transform3D.IDENTITY)
	_follow(shield_mesh, bone_shield, Transform3D.IDENTITY)
	_follow_soul_weapon(st)
	_follow(core, bone_chest, Transform3D(Basis.IDENTITY, Vector3(0, 0.10, 0.21)))
	if player.armor != null and player.armor.tier == ArmorState.Tier.BOXERS:
		core_mat.emission_energy_multiplier = 2.5 + sin(time * 5.0) * 1.2
	if st != last_state:
		if st == "dodge":
			dodge_clip = _dodge_dir_clip()
		elif st == "hurt":
			_hurt_flip = not _hurt_flip
			hurt_clip = "Hit_A" if _hurt_flip else "Hit_B"
		elif last_state == "aerial" and st == "locomotion" and _fall_min < -5.0:
			_force("Jump_Land", 0.22, 1.6)
		last_state = st
	if not player.is_on_floor():
		_fall_min = minf(_fall_min, player.velocity.y)
	elif st != "aerial":
		_fall_min = 0.0
	if forced_left > 0.0:
		forced_left -= delta
		if current != forced:
			_play_fast(forced, forced_speed)
		return
	var want := _desired()
	var restart: bool = st == "melee" and player.combo_step != last_combo
	if want != current or restart:
		if st == "melee":
			# Sync the clip to the step's combo window from
			# tuning (Phase B cadence; apex ~hit frame).
			var step: int = clampi(player.combo_step, 0, player.cfg.combo_durations.size() - 1)
			_play_timed(want, player.cfg.combo_durations[step], 1.8, 4.2)
		elif st == "heavy_chop" or st == "soul_swing":
			# The full overhead windup + slam inside the 0.52 s
			# window, apex aligned to heavy_chop_active_at.
			_play_timed(want, player.cfg.heavy_chop_duration, 1.4, 3.2, 0.05)
		elif st == "draw_soul_weapon":
			# The chop clip's raise reads as the committed draw,
			# squeezed into the draw window.
			_play_timed(want, player.cfg.soul_draw_duration, 1.0, 4.0, 0.05)
		elif st == "dodge":
			_play_timed(want, player.cfg.dodge_duration, 1.0, 5.0)
		else:
			_play(want)
	last_combo = player.combo_step
