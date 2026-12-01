class_name ShieldedBoneguard
extends EnemyBase
## Blocks frontal sword hits with its shield. Plunge and heavy hits
## (combo finisher / Grim cleave) damage the shield; when it breaks,
## frontal hits land. Plunge always bypasses.

var shield_durability: float = 20.0
var shield_broken_guard: bool = false
var _alt: int = 0

func _init() -> void:
	hp_max = 45
	move_speed = 2.4
	attack_cooldown = 0.95
	attack_range = 1.8
	spirit_value = 4
	gold_value = 12
	telegraph_time = 0.65

func pick_attack() -> int:
	_alt = 1 - _alt
	return _alt

func attack_clip(v: int) -> String:
	return "1H_Melee_Attack_Chop" if v == 1 else "Block_Attack"

func death_clip() -> String:
	return "Death_C_Skeletons"

func block_advance() -> bool:
	return true

func has_taunt() -> bool:
	return true

func _shatter() -> void:
	shield_durability = 0.0
	shield_broken_guard = true
	var sh: Node = get_node_or_null("Visual/Rig/Skeleton3D/BigShield")
	if sh:
		sh.hide()  # the broken shield visibly comes off
	hit_blocked.emit(global_position + Vector3(0, 1.2, 0), true)

func take_hit(damage: int, attacker_pos: Vector3, opts: Dictionary = {}) -> bool:
	if dead or damage <= 0:
		return false
	var is_plunge: bool = bool(opts.get("plunge", false))
	var is_heavy: bool = bool(opts.get("heavy", false))
	# Downward Plunge shatters the shield outright, then bites.
	# So does a Soul Greatsword hit (Part 1: opts.shatter).
	var is_shatter: bool = is_plunge or bool(opts.get("shatter", false))
	if is_shatter and not shield_broken_guard:
		_shatter()
	if not is_shatter and not shield_broken_guard:
		var to_attacker: Vector3 = attacker_pos - global_position
		to_attacker.y = 0.0
		var fwd: Vector3 = -global_transform.basis.z
		fwd.y = 0.0
		if to_attacker.length() > 0.01 and fwd.normalized().dot(to_attacker.normalized()) > 0.3:
			if is_heavy:
				shield_durability -= float(damage)
				if shield_durability <= 0.0:
					_shatter()
				stagger = 0.3
			else:
				# CLANG: light frontal hits spark off the shield —
				# no damage, a metallic ping, and the attacker's
				# swing recoils.
				hit_blocked.emit(attacker_pos + Vector3(0, 0.6, 0), false)
				if bool(opts.get("melee", false)) and player != null \
						and is_instance_valid(player) and player is CharacterBody3D:
					var away: Vector3 = player.global_position - global_position
					away.y = 0.0
					if away.length() > 0.01:
						(player as CharacterBody3D).velocity += away.normalized() * 2.2
			# Non-heavy frontal hits are fully blocked.
			return false
	return super.take_hit(damage, attacker_pos, opts)
