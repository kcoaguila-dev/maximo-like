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
# Combo cadence (Phase B): per-step swing duration, swept active
# window [start, end] and reach. The hit query runs on every
# physics frame inside the window; each target is hit once.
@export var combo_durations: Array[float] = [0.30, 0.32, 0.48]
@export var combo_active_starts: Array[float] = [0.07, 0.08, 0.16]
@export var combo_active_ends: Array[float] = [0.16, 0.17, 0.27]
@export var combo_ranges: Array[float] = [2.0, 2.1, 2.4]
@export var hitstop_seconds: float = 0.04
@export var plunge_damage: int = 24
@export var plunge_bounce_velocity: float = 9.8

@export var shield_max_durability: float = 30.0
# Shield Boomerang (unified durability, Maximo rule): a throw
# spends the shield's own bar - 3 throws from full, and a throw
# that empties the bar breaks it. Aggressive play feeds it back:
# melee kills and timed parries restore durability (never while
# broken; repairs stay shrine-only).
@export var shield_throw_cost: float = 10.0
@export var shield_kill_restore: float = 4.0
@export var shield_parry_restore: float = 8.0
# Retired 2026-11-30 (Kazuo: no shield auto-regeneration - repairs
# are shrine-only). Kept so existing tuning.tres loads unchanged.
@export var shield_regen_per_second: float = 5.0
@export var shield_regen_delay: float = 2.0

# Retired 2026-12-01 (shield unification): the separate throw-charge
# economy is gone - throws spend shield durability itself. Kept so
# existing tuning.tres loads unchanged.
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
# Mantle rework (Phase B): a short arced state, not a teleport.
@export var mantle_duration: float = 0.16
@export var mantle_arc_height: float = 0.35
@export var plunge_fall_speed: float = 22.0
# Plunge magnetism (Phase B): while plunging, steer toward the
# nearest enemy / unopened chest / plunge bell below in radius.
@export var plunge_magnet_radius: float = 2.2
# A plunge strike only fires after the dive has descended at
# least this far — a "dive" that starts standing on the target
# (capsule floor flicker) lands instead of bouncing (Phase E).
@export var plunge_min_dive_descent: float = 0.12
@export var plunge_magnet_speed: float = 6.0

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

# Retired in Part 1 (soul weapon): spirits no longer reforge
# armor. Kept so existing tuning.tres loads unchanged.
@export var spirits_per_armor_upgrade: int = 40
# Soul Weapon (Part 1): spirits bank into a charge pool; one
# charge fuels one committed soul swing. Armor never comes
# from kills — shrine/shop/pickups only.
@export var soul_weapon_max_charges: int = 3
@export var spirits_per_soul_charge: int = 20
@export var soul_draw_duration: float = 0.38
@export var iron_bastard_damage_mult: float = 1.3
@export var iron_bastard_range_bonus: float = 0.25
@export var soul_greatsword_damage_mult: float = 1.85
@export var soul_greatsword_range_bonus: float = 0.65
@export var gold_plunge_shockwave_radius: float = 2.4
@export var gold_plunge_shockwave_damage: int = 12
@export var gold_finisher_bonus_damage: int = 4
@export var gold_finisher_range_bonus: float = 0.6

@export var relic_flameblade_mult: float = 1.5
@export var relic_storm_radius: float = 5.0
@export var relic_storm_damage: int = 10
@export var relic_quake_radius: float = 3.8
@export var relic_quake_damage: int = 14
# Phase C: mid-air throw hang-time floor, disc ignition
# (brazier proximity on the ground plane, damage multiplier),
# synergy numbers and the Glass Ember curse.
@export var throw_air_hang_velocity: float = 1.2
@export var disc_ignite_radius: float = 1.1
@export var disc_ignite_damage_mult: float = 1.5
@export var cinder_quake_duration: float = 2.5
@export var cinder_quake_tick_seconds: float = 0.5
@export var cinder_quake_tick_damage: int = 6
@export var cinder_disc_chain_fire_damage: int = 6
@export var glass_ember_damage_mult: float = 1.4
@export var glass_ember_gain_mult: float = 2.0
@export var shop_cost_gold_armor: int = 50
@export var shop_cost_shield_refill: int = 25
@export var shop_cost_relic: int = 75
@export var shop_cost_extra_life: int = 100
@export var shop_cost_glass_ember: int = 50
@export var starting_lives: int = 3
@export var max_lives: int = 99

@export var hurt_stun_seconds: float = 0.28
@export var post_hit_invuln_seconds: float = 0.75
@export var parry_window_seconds: float = 0.20
# Player damage / hazard constants (externalized in Phase E;
# values unchanged from the literals they replaced).
@export var parry_hitstop_seconds: float = 0.08
@export var block_durability_damage: float = 12.0
@export var hurt_knockback_horizontal: float = 6.0
@export var hurt_knockback_upward: float = 2.0
@export var void_kill_y: float = -20.0
@export var lethal_fall_height: float = 8.0
@export var combo_idle_reset_seconds: float = 0.8
@export var combo_step_impulses: Array[float] = [2.5, 2.8, 5.2]
@export var dodge_speed: float = 8.6
@export var dodge_duration: float = 0.28
@export var dodge_iframes: float = 0.22
@export var dodge_cooldown: float = 0.48
@export var spin_slash_damage: int = 14
@export var spin_slash_radius: float = 2.6
@export var air_slash_damage: int = 10
@export var heavy_chop_damage: int = 30
@export var heavy_chop_duration: float = 0.85
@export var heavy_chop_active_at: float = 0.40
@export var heavy_chop_active_end: float = 0.50
@export var heavy_chop_impulse: float = 4.5
@export var heavy_chop_range: float = 2.3
@export var heavy_knockback_horizontal: float = 9.0
@export var heavy_knockback_upward: float = 3.5
@export var parry_stagger_seconds: float = 1.2

# Attack director (Phase B): windup tokens cap simultaneous
# attackers; tokenless enemies hold a flank ring instead.
@export var max_simultaneous_attackers: int = 2
@export var director_flank_distance: float = 1.1
# Enemy attack cycle (Maximo rebuild): windup -> STRIKE PHASE
# (committed decaying lunge, cone re-tested every physics frame,
# always fires — whiffs included) -> recovery back-off toward
# the flank ring. The director token is held until recovery
# ends, so a pack trades places instead of face-hugging.
@export var enemy_strike_duration: float = 0.18
@export var enemy_strike_lunge_speed: float = 5.0
@export var enemy_recover_time: float = 0.5
@export var enemy_recover_backoff_mult: float = 0.55
# Approach softening: inside aggro_range * this fraction of the
# way in, chase speed scales down — enemies walk the last
# stretch instead of sprinting to contact. Chase facing is
# turn-capped (the windup-start snap stays instant: that snap
# IS the commitment read).
@export var approach_slow_radius_mult: float = 0.45
@export var approach_slow_mult: float = 0.75
@export var enemy_turn_rate: float = 7.0
# Telegraph glint colors (Phase B): parryable attacks flash warm
# amber-gold; heavy / unblockable AoE flashes crimson.
@export var telegraph_parryable_color: Color = Color(1.0, 0.72, 0.22)
@export var telegraph_heavy_color: Color = Color(1.0, 0.10, 0.16)
# Bell Tower Warden Phase 2 (Phase B, below the HP fraction):
# faster cycle, Sweep chains into Whirlwind, Slam rings twice.
@export var warden_phase2_hp_fraction: float = 0.5
@export var warden_phase2_cooldown_mult: float = 0.75
@export var warden_phase2_slam_delay: float = 0.45
# Crypt Captain (Part 2): the Elite Keybearer guarding the
# SealedGate approach. Frontal shield like a Boneguard, plus a
# deterministic cleave / lunge-slam alternation.
@export var captain_hp: int = 65
@export var captain_move_speed: float = 2.7
@export var captain_attack_range: float = 2.0
@export var captain_gold_value: int = 35
@export var captain_spirit_value: int = 15
@export var captain_telegraph_time: float = 0.62
@export var captain_attack_cooldown: float = 1.05
@export var captain_shield_durability: float = 30.0
@export var captain_slam_telegraph_scale: float = 1.45
@export var captain_slam_recovery: float = 1.6
@export var captain_slam_lunge: float = 7.0
@export var captain_cleave_radius: float = 2.6
# Gate Key (Part 2): pops out of the Captain, bounces once,
# then magnet-collects into the player (LootOrb timing shape).
@export var gate_key_bounce_seconds: float = 0.55
@export var gate_key_magnet_speed: float = 11.0
# Soul Weapon Pedestal (Part 2): touch radius that claims it.
@export var pedestal_claim_radius: float = 1.7
# Armor-strip debris (Phase B): plates that fly off on a tier loss.
@export var armor_shard_count: int = 5
# LootOrb chime escalation (Phase B): rapid pickups climb in pitch.
@export var orb_chime_window: float = 0.45
@export var orb_chime_step: float = 0.04
@export var orb_chime_max_mult: float = 1.45

# Tech art (Phase D): camera FOV kicks ease back to base at
# fov_kick_ease_rate deg/s; the heavy kick holds full for
# fov_kick_heavy_hold seconds first. Lock-on framing bias is the
# fraction of the residual target angle applied to the camera.
@export var fov_kick_dodge: float = 3.5
@export var fov_kick_plunge: float = 4.5
@export var fov_kick_heavy: float = 3.0
@export var fov_kick_heavy_hold: float = 0.18
@export var fov_kick_ease_rate: float = 26.0
@export var camera_lockon_bias: float = 0.16
# Impact light flasher (Phase D): a pooled pair of OmniLights,
# one 0.08 s pulse per parry / flame hit / storm arc.
@export var impact_flash_seconds: float = 0.08
@export var impact_flash_energy: float = 3.0
@export var impact_flash_range: float = 4.5
@export var impact_flash_parry_color: Color = Color(1.0, 0.84, 0.30)
@export var impact_flash_flame_color: Color = Color(1.0, 0.55, 0.16)
@export var impact_flash_storm_color: Color = Color(0.45, 0.90, 1.0)
# VFX pools (Phase D): pre-allocated spark streaks / arc materials.
@export var vfx_spark_pool_size: int = 48
@export var vfx_arc_pool_size: int = 8
# Bog mist (Phase D): soft emerald quads drifting over the Acid Bog.
@export var bog_mist_count: int = 6

# Moving ground (Maximo set-pieces): ping-pong platform timings,
# one-way travel seconds + dwell pause at each end. The bog
# ferry slides ~12 m of acid; the gorge lift rises ~8.9 m, so it
# gets a slower cycle and a longer dwell to step on/off.
@export var moving_platform_bog_cycle: float = 8.0
@export var moving_platform_bog_dwell: float = 1.2
@export var moving_platform_lift_cycle: float = 6.5
@export var moving_platform_lift_dwell: float = 1.6

@export var validator_safety_factor: float = 0.80
@export var death_gold_drop_fraction: float = 0.5

# Sandbox loot fountains (physical LootOrbs; accounting stays instant).
@export var breakable_gold_orbs: int = 3
@export var breakable_spirit_orbs: int = 1
@export var chest_gold_orbs: int = 4
@export var chest_spirit_orbs: int = 2
@export var breakable_gold_value: int = 6
@export var breakable_spirit_value: int = 2
