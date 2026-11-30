class_name TuningConfig
extends Resource
## Single source of truth for gameplay numbers. Instance: config/tuning.tres.

@export var gravity: float = 30.0
@export var move_speed: float = 6.4
@export var acceleration: float = 65.0
@export var jump_velocity: float = 9.3
@export var double_jump_scale: float = 0.85
@export var coyote_time: float = 0.12
@export var jump_buffer: float = 0.14
@export var action_buffer_seconds: float = 0.18

@export var gold_hp: int = 3
@export var silver_hp: int = 2
@export var boxers_hp: int = 1
@export var boxers_speed_multiplier: float = 1.15
@export var boxers_spirit_multiplier: float = 2.0

@export var combo_damage: Array[int] = [10, 10, 14]
@export var hitstop_seconds: float = 0.04
@export var plunge_damage: int = 24
@export var plunge_bounce_velocity: float = 9.8

@export var shield_max_durability: float = 30.0
# Retired 2026-11-30 (Kazuo: no shield auto-regeneration - repairs
# are shrine-only). Kept so existing tuning.tres loads unchanged.
@export var shield_regen_per_second: float = 5.0
@export var shield_regen_delay: float = 2.0

# Shield Boomerang (Death's Door pivot): charges are earned by melee, not
# a transformation gauge. Grim duration tuning was removed with Grim Mode.
@export var throw_max_charges: int = 3
@export var throw_charge_per_kill: float = 0.5
@export var throw_charge_per_bounce: float = 0.5
@export var throw_damage: int = 16
@export var throw_speed: float = 14.0
@export var throw_max_range: float = 10.0
@export var pogo_chain_step_bonus: float = 0.5
@export var pogo_chain_max_mult: float = 2.0

@export var air_control: float = 0.8
@export var mantle_min_rise: float = 0.25
@export var mantle_max_rise: float = 1.1
@export var plunge_fall_speed: float = 22.0

@export var camera_distance: float = 5.3
@export var camera_pitch_min: float = -0.95
@export var camera_pitch_max: float = 0.5
@export var camera_sensitivity: float = 0.0035
@export var camera_pivot_height: float = 1.5
@export var camera_default_pitch: float = -0.16
@export var camera_auto_align_rate: float = 1.8
@export var camera_auto_align_delay: float = 0.6
@export var lockon_turn_rate: float = 6.0

@export var sfx_pitch_variance: float = 0.08
@export var shake_decay: float = 4.5
@export var shake_max_offset: float = 0.22
@export var shake_light: float = 0.18
@export var shake_medium: float = 0.38
@export var shake_heavy: float = 0.65

@export var spirits_per_armor_upgrade: int = 40
@export var gold_plunge_shockwave_radius: float = 2.4
@export var gold_plunge_shockwave_damage: int = 12
@export var gold_finisher_bonus_damage: int = 4
@export var gold_finisher_range_bonus: float = 0.6

@export var relic_flameblade_mult: float = 1.5
@export var relic_storm_radius: float = 5.0
@export var relic_storm_damage: int = 10
@export var relic_quake_radius: float = 3.8
@export var relic_quake_damage: int = 14
@export var shop_cost_gold_armor: int = 50
@export var shop_cost_shield_refill: int = 25
@export var shop_cost_relic: int = 75
@export var shop_cost_extra_life: int = 100
@export var starting_lives: int = 3
@export var max_lives: int = 99

@export var hurt_stun_seconds: float = 0.28
@export var post_hit_invuln_seconds: float = 0.75
@export var parry_window_seconds: float = 0.20
@export var combo_step_impulses: Array[float] = [2.5, 2.8, 5.2]
@export var dodge_speed: float = 8.6
@export var dodge_duration: float = 0.28
@export var dodge_iframes: float = 0.22
@export var dodge_cooldown: float = 0.45
@export var spin_slash_damage: int = 14
@export var spin_slash_radius: float = 2.6
@export var air_slash_damage: int = 10
@export var heavy_chop_damage: int = 25
@export var heavy_chop_duration: float = 0.52
@export var heavy_chop_active_at: float = 0.22
@export var heavy_chop_impulse: float = 4.5
@export var heavy_chop_range: float = 2.3
@export var heavy_knockback_horizontal: float = 9.0
@export var heavy_knockback_upward: float = 3.5
@export var parry_stagger_seconds: float = 1.2

@export var validator_safety_factor: float = 0.80
@export var death_gold_drop_fraction: float = 0.5

# Sandbox loot fountains (physical LootOrbs; accounting stays instant).
@export var breakable_gold_orbs: int = 3
@export var breakable_spirit_orbs: int = 1
@export var chest_gold_orbs: int = 4
@export var chest_spirit_orbs: int = 2
@export var breakable_gold_value: int = 6
@export var breakable_spirit_value: int = 2
