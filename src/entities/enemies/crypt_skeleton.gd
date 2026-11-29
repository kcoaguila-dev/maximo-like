class_name CryptSkeleton
extends EnemyBase
## Basic sword trooper: teaches spacing and combo rhythm.

func _init() -> void:
	# Dread tuning: 35 HP survives a basic 10+10+14 combo at 1 HP — a
	# fourth hit, a plunge, the boomerang, or Gold has to finish it.
	hp_max = 35
	move_speed = 3.5
	attack_range = 1.7
	telegraph_time = 0.42
	attack_cooldown = 0.85
	spirit_value = 2
	gold_value = 5
