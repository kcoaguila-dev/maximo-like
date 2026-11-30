extends Node
## KayKit Knight driver: FSM -> clip mapping with crossfades, 3-tier
## armor tints on armor_changed, sword/shield/core bone-follow, Ember
## Core pulse at 1 HP. Visual only — never mutates gameplay.

const HIDE_ATTACH: Array = ["1H_Sword", "2H_Sword", "1H_Sword_Offhand", "Badge_Shield", "Round_Shield", "Spike_Shield", "Rectangle_Shield"]
const BODY_MESHES: Array = ["Knight_Body", "Knight_Head", "Knight_ArmLeft", "Knight_ArmRight", "Knight_LegLeft", "Knight_LegRight"]
const ONE_SHOTS: Array = ["melee", "dodge", "hurt", "plunge"]

var player: PlayerController
var ap: AnimationPlayer
var skel: Skeleton3D
var sword_mesh: Node3D
var shield_mesh: Node3D
var core: MeshInstance3D
var core_mat: StandardMaterial3D
var tinted: Array = []
var bone_sword: int = -1
var bone_shield: int = -1
var bone_chest: int = -1
var tex: Texture2D
var current: String = ""
var last_state: String = ""
var last_combo: int = -1
var time: float = 0.0

func _ready() -> void:
	player = get_parent() as PlayerController
	var knight: Node3D = player.get_node("BodyPivot/Visual/Knight")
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
	core = player.get_node("BodyPivot/Visual/BoxersSet/EmberCore") as MeshInstance3D
	core_mat = core.material_override as StandardMaterial3D
	tex = load("res://assets/packs/hero/knight_texture.png") as Texture2D
	for n in BODY_MESHES:
		tinted.append(knight.find_child(n))
	var helm: Node = skel.get_node_or_null("Knight_Helmet")
	if helm != null and helm.get_child_count() > 0:
		tinted.append(helm.get_child(0))
	player.armor_changed.connect(func(_t: int, _h: int) -> void: _apply_tier())
	_apply_tier()
	_play("Idle")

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
	for mi in tinted:
		(mi as MeshInstance3D).material_override = m

func _follow(node: Node3D, bone: int, offset: Transform3D) -> void:
	if bone >= 0:
		node.global_transform = skel.global_transform * skel.get_bone_global_pose(bone) * offset

func _play(clip: String) -> void:
	if clip == "" or not ap.has_animation(clip):
		return
	ap.play(clip, 0.12)
	current = clip

func _state() -> String:
	return player.fsm.current_name if player.fsm != null else "locomotion"

func _desired() -> String:
	match _state():
		"hurt":
			return "Hit_A"
		"dodge":
			return "Dodge_Forward"
		"melee":
			return "1H_Melee_Attack_Chop" if player.combo_step <= 1 else "1H_Melee_Attack_Slice_Diagonal"
		"plunge":
			return "1H_Melee_Attack_Stab"
		"guard":
			return "Blocking"
		"aerial":
			return "Jump_Full_Short" if player.velocity.y > 0.5 else "Jump_Idle"
		_:
			var h := Vector2(player.velocity.x, player.velocity.z).length()
			return "Running_A" if h > 0.6 else "Idle"

func _process(delta: float) -> void:
	time += delta
	_follow(sword_mesh, bone_sword, Transform3D.IDENTITY)
	_follow(shield_mesh, bone_shield, Transform3D.IDENTITY)
	_follow(core, bone_chest, Transform3D(Basis.IDENTITY, Vector3(0, 0.10, 0.21)))
	if player.armor != null and player.armor.tier == ArmorState.Tier.BOXERS:
		core_mat.emission_energy_multiplier = 2.5 + sin(time * 5.0) * 1.2
	var st: String = _state()
	var want := _desired()
	var restart: bool = st != last_state and st in ONE_SHOTS
	if st == "melee" and player.combo_step != last_combo:
		restart = true
	if want != current or restart:
		_play(want)
	last_state = st
	last_combo = player.combo_step
