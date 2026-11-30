class_name ShieldedBoneguard
extends EnemyBase
## Blocks frontal sword hits with its shield. Plunge and heavy hits
## (combo finisher / Grim cleave) damage the shield; when it breaks,
## frontal hits land. Plunge always bypasses.

var shield_durability: float = 20.0
var shield_broken_guard: bool = false

func _init() -> void:
	hp_max = 45
	move_speed = 2.4
	attack_cooldown = 0.95
	attack_range = 1.8
	spirit_value = 4
	gold_value = 12
	telegraph_time = 0.65

func take_hit(damage: int, attacker_pos: Vector3, opts: Dictionary = {}) -> bool:
	if dead or damage <= 0:
		return false
	var is_plunge: bool = bool(opts.get("plunge", false))
	var is_heavy: bool = bool(opts.get("heavy", false))
	if not is_plunge and not shield_broken_guard:
		var to_attacker: Vector3 = attacker_pos - global_position
		to_attacker.y = 0.0
		var fwd: Vector3 = -global_transform.basis.z
		fwd.y = 0.0
		if to_attacker.length() > 0.01 and fwd.normalized().dot(to_attacker.normalized()) > 0.3:
			if is_heavy:
				shield_durability -= float(damage)
				if shield_durability <= 0.0:
					shield_broken_guard = true
					var sh: Node = get_node_or_null("Visual/Rig/Skeleton3D/BigShield")
					if sh:
						sh.hide()  # the broken shield visibly comes off
				stagger = 0.3
			# Non-heavy frontal hits are fully blocked.
			return false
	return super.take_hit(damage, attacker_pos, opts)
