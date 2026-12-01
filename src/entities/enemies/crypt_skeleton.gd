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
	move_speed = 4.1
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

## Leap-chop (variant 1) on the cycle hooks: a harder, longer
## lunge with a real hop — the old one-shot impulse numbers,
## carried by the strike phase instead. The hit still obeys
## the frontal cone every frame of the leap, so a player who
## dodged behind it is not clipped.
func strike_duration(v: int) -> float:
	return 0.26 if v == 1 else tuning_cfg().enemy_strike_duration

func strike_lunge_speed(v: int) -> float:
	return 7.0 if v == 1 else tuning_cfg().enemy_strike_lunge_speed

func strike_hop(v: int) -> float:
	return 2.5 if v == 1 else 0.0
