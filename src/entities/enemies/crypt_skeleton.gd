class_name CryptSkeleton
extends EnemyBase
## Basic sword trooper: teaches spacing and combo rhythm. Alternates
## a quick horizontal slash with a telegraphed leap-chop (longer
## windup, lunging strike) so its two patterns read differently.

var _alt: int = 0

func _init() -> void:
	# Dread tuning: 35 HP survives a basic 10+10+14 combo at 1 HP — a
	# fourth hit, a plunge, the boomerang, or Gold has to finish it.
	hp_max = 24
	move_speed = 3.5
	attack_range = 1.7
	telegraph_time = 0.42
	attack_cooldown = 0.85
	spirit_value = 2
	gold_value = 5

func pick_attack() -> int:
	_alt = 1 - _alt
	return _alt

func telegraph_scale(v: int) -> float:
	return 1.45 if v == 1 else 1.0  # leap-chop anticipation

func attack_clip(v: int) -> String:
	return "1H_Melee_Attack_Jump_Chop" if v == 1 else "1H_Melee_Attack_Slice_Horizontal"

func death_clip() -> String:
	return "Death_C_Skeletons"

func has_taunt() -> bool:
	return true

func on_strike(_dist: float) -> void:
	if attack_variant == 1:
		# Leap-chop: the strike itself carries the skeleton forward,
		# but the hit still obeys the frontal cone — a player who
		# dodged behind the leap is not clipped by it.
		struck.emit(attack_range + 0.2, false)
		var fwd: Vector3 = -global_transform.basis.z
		fwd.y = 0.0
		if fwd.length() > 0.01:
			velocity += fwd.normalized() * 7.0 + Vector3(0, 2.5, 0)
		if _strike_lands():
			player.take_damage(1, global_position)
	else:
		super.on_strike(_dist)
