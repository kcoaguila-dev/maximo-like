# ARCHITECTURE — Grimwarden

## Layers
- `src/core/` — pure logic (`RefCounted`, no SceneTree): `armor_state.gd`, `combat_math.gd`, `jump_metrics.gd`, `stage_validator.gd`, `tuning_config.gd`.
- `src/entities/` — thin Node adapters (Phase 1+): player controller, camera rig, one file per FSM state; enemies.
- `src/world/` — stages and prefabs. Platform gaps/heights must pass `stage_validator.gd` against `tuning.tres`.
- `src/ui/` — HUD subscribes to signals only; zero gameplay logic.
- `config/tuning.tres` — the only place gameplay numbers live.

## Core contracts (Phase 0)
- `ArmorState.new(start_tier)`; `take_damage() -> Tier`, `upgrade() -> Tier`, `hp()`, `speed_multiplier(cfg)`, `spirit_multiplier(cfg)`, `is_dead()`. Emits no signals itself (pure); the player node wraps it and emits `armor_changed`.
- `CombatMath` (static): `shield_after_block(durability, incoming, cfg) -> Dictionary`, `throw_charge_after_event(charges, event, cfg) -> float`, `can_throw_shield(charges, shield_broken) -> bool`, `pogo_multiplier(chain, cfg) -> float`, `apply_spirits(...) -> Dictionary`, `combo_damage(step, cfg) -> int`.
- `JumpMetrics` (static): `max_jump_height(jump_vel, gravity)`, `flat_air_time(jump_vel, gravity)`, `max_gap_distance(speed, jump_vel, gravity)`, `double_jump_height(jump_vel, scale, gravity)`.
- `StageValidator` (static): `validate_gap(gap_m, cfg) -> Dictionary{ok, reach_m, allowed_m}`, `validate_step(height_m, cfg) -> Dictionary`, `validate_level(checks: Array, cfg) -> Array` of failure dictionaries (empty = pass). Fail-closed: non-positive inputs are failures, never passes.

## Dependency rules
Core never preloads entity/world/UI scripts. Entities may preload core. UI depends only on signal names documented here.

## Phase 2 notes
- Combat lives in FSM states (`melee_combo_state`, `plunge_state`, `shield_guard_state`, `hurt_grim_state`); hit detection is range+arc queries against the `enemies`/`breakable` groups from the player, resolved through each target's single `take_hit` entry point.
- Known soft-cap exception: `player_controller.gd` exceeds the ~120-line target after Phases 1-2 (input adapter + FSM host + combat API). Splitting its combat API into a component is a recorded cleanup item, not silently ignored.
