class_name CryptCaptain
extends ShieldedBoneguard
## Elite Keybearer (Part 2): a Boneguard scaled up and tinted
## dark gold, holding the Belfry Key on his hip in plain sight
## while he guards the SealedGate approach. The frontal shield
## rules are the Boneguard's (Heavy Chop, Plunge, Parry,
## Boomerang, Soul Weapon and flanking counter it). His own
## pattern is a deterministic alternation: a parryable amber
## wide cleave, then an unblockable crimson overhead
## lunge-slam whose long recovery is the punish window.
## An elite, not an Act Boss: NO HP bar — wound tells only.
## On death he drops the GateKey that opens the SealedGate.

const GateKeyScene := preload("res://src/world/prefabs/gate_key.tscn")
const CLEAVE := 0
const SLAM := 1

var _next_attack: int = CLEAVE
var _key_mount: Node3D = null

func _init() -> void:
	var cfg: TuningConfig = tuning_cfg()
	hp_max = cfg.captain_hp
	move_speed = cfg.captain_move_speed
	attack_range = cfg.captain_attack_range
	attack_cooldown = cfg.captain_attack_cooldown
	gold_value = cfg.captain_gold_value
	spirit_value = cfg.captain_spirit_value
	telegraph_time = cfg.captain_telegraph_time
	shield_durability = cfg.captain_shield_durability

func _ready() -> void:
	super._ready()
	_key_mount = get_node_or_null("KeyMount")
	died.connect(_on_died)
	_tint_dark_gold()

## The key on his hip slowly turns, catching the light — the
## objective reads from across the terrace before any prompt.
func _process(delta: float) -> void:
	if _key_mount != null and not dead:
		_key_mount.rotation.y += delta * 1.4

## Deterministic alternation: cleave, slam, cleave, slam...
func pick_attack() -> int:
	var v: int = _next_attack
	_next_attack = SLAM if v == CLEAVE else CLEAVE
	return v

func attack_clip(v: int) -> String:
	return "2H_Melee_Attack_Chop" if v == SLAM else "1H_Melee_Attack_Slice_Horizontal"

## The slam winds up slower — its crimson tell gets time to read.
func telegraph_scale(v: int) -> float:
	return tuning_cfg().captain_slam_telegraph_scale if v == SLAM else 1.0

## The readable tell (Warden pattern): cleave flashes parryable
## amber-gold; the slam flashes crimson = heavy / unblockable.
func telegraph_color() -> Color:
	return tuning_cfg().telegraph_heavy_color if attack_variant == SLAM \
		else tuning_cfg().telegraph_parryable_color

## The cleave is genuinely wide: a near half-plane frontal arc
## at cleave radius, not the standard ~75-degree cone.
func _strike_lands() -> bool:
	if attack_variant != CLEAVE:
		return super._strike_lands()
	if player == null or not is_instance_valid(player):
		return false
	var to_p: Vector3 = player.global_position - global_position
	to_p.y = 0.0
	if to_p.length() > tuning_cfg().captain_cleave_radius or to_p.length() < 0.01:
		return false
	var fwd: Vector3 = -global_transform.basis.z
	fwd.y = 0.0
	if fwd.length() < 0.01:
		return false
	return fwd.normalized().dot(to_p.normalized()) >= 0.05

## Both patterns on the cycle hooks. The cleave (0) tests its
## wide near-half-plane arc (see _strike_lands) at cleave radius
## and reports that radius to the reach arc / ground sector;
## the slam (1) lunges at captain_slam_lunge, lands with the
## "unblockable" damage kind, and its recovery IS the punish
## window — captain_slam_recovery seconds of back-off where he
## cannot wind up again.
func strike_lunge_speed(v: int) -> float:
	return tuning_cfg().captain_slam_lunge if v == SLAM \
		else tuning_cfg().enemy_strike_lunge_speed

func strike_radius(v: int) -> float:
	return tuning_cfg().captain_cleave_radius if v == CLEAVE \
		else attack_range + 0.2

func strike_cone_dot(v: int) -> float:
	return 0.05 if v == CLEAVE else 0.25

func strike_damage_kind(v: int) -> String:
	return "unblockable" if v == SLAM else ""

func recover_time(v: int) -> float:
	return tuning_cfg().captain_slam_recovery if v == SLAM \
		else tuning_cfg().enemy_recover_time

## Dark-gold tint on the body meshes only — blade and shield
## keep their bright steel so the guard read is untouched.
## (Bakes into the same base albedos the wound darkening and
## hit-flash restore already use.)
func _tint_dark_gold() -> void:
	var tint := Color(0.74, 0.60, 0.36)
	for mi in _telegraph_meshes:
		if "Skeleton_Warrior" in mi.name and _base_albedos.has(mi):
			_base_albedos[mi] = _base_albedos[mi] * tint
			if mi.material_override:
				mi.material_override.albedo_color = _base_albedos[mi]

## The key pops out of the falling Captain (deferred: died
## fires inside take_hit's physics step).
func _on_died(_e) -> void:
	var pos: Vector3 = global_position
	var host: Node = get_parent()
	if host == null:
		return
	var target = player
	(func() -> void:
		if not is_instance_valid(host):
			return
		var key = GateKeyScene.instantiate()
		host.add_child(key)
		key.setup(pos, pos.y, target)).call_deferred()
