# ARCHITECTURE — Grimwarden

Godot 4 (verified headless on 4.3.stable; design target 4.5+). The
invariants in `docs/CONTROL_DOC.md` govern everything below: pure core,
signals up / calls down, all tuning in `config/tuning.tres`, scripts at
~120 lines or less where practical.

## Layers & module inventory

### `src/core/` — pure logic (`RefCounted`, zero SceneTree deps)
- `armor_state.gd` — the Gold -> Silver -> Boxers tier machine (HP per
  tier, speed/spirit multipliers, `respawn()` to Silver).
- `combat_math.gd` — static combat rules: shield block/regen, throw
  charges, pogo multiplier, spirit auto-reforge, combo damage, gold
  kept on death.
- `movement_math.gd` — coyote/jump-buffer decisions, mantle eligibility.
- `camera_math.gd` — yaw/pitch stepping for the orbit rig.
- `jump_metrics.gd` — jump height, air time, max gap (feeds the validator).
- `stage_validator.gd` — fail-closed gap/step validation at 80% of max
  jump reach; level checks are data in `stage_01_layout.gd`.
- `stage_score.gd` — the S/A/B/C mastery grade from kills/secrets/deaths.
- `tuning_config.gd` — the `TuningConfig` resource class; every gameplay
  number is an export here and set in `config/tuning.tres`.

### `src/entities/player/` — the knight (thin Node adapters over core)
- `player_controller.gd` — CharacterBody3D host: input adapter, FSM
  host, physics, mantle raycasts (MantleLow/High/Top), checkpoint and
  death/respawn wiring, the `do_*`/`set_move` test hooks.
- `player_combat.gd` — the combat API as statics on the controller:
  swing hits, `take_damage` (returns "parried"/"blocked"/"hurt"/...),
  parry, boomerang throw, spin/air slash, `reward_kill`, `die`.
- `player_gold.gd`, `player_input.gd` — gold purse + InputMap polling.
- `camera_rig.gd` — orbit camera (SpringArm + trauma shake node).
- `shield_boomerang.gd/.tscn` — the thrown shield projectile.
- `gold_shockwave_ring.gd` — the Gold plunge shockwave visual/physics.
- `states/` — one file per FSM state: `state_machine.gd`,
  `locomotion_state.gd`, `aerial_state.gd` (double jump, air slash,
  mantle, plunge entry), `melee_combo_state.gd`, `plunge_state.gd`,
  `shield_guard_state.gd`, `dodge_state.gd`, `hurt_grim_state.gd`.

### `src/entities/enemies/`
- `enemy_base.gd` — shared brain (idle -> chase -> telegraphed strike),
  committed-swing poise, strike lunge, flank bias, hit-flash, wound
  darkening, heavy launches + domino knockback, `take_hit(damage, pos,
  opts)` as the single entry point, `apply_stagger()`.
- `crypt_skeleton.gd`, `shielded_boneguard.gd`, `grave_spitter.gd`
  (+ `spitter_projectile.gd` — arcing orb with parry reflection),
  `belfry_crow.gd` (hover/swoop flier), `bell_tower_warden.gd`
  (gatekeeper; `hp_changed` signal + `show_boss_bar` export),
  `shockwave.gd` (the Warden's jumpable slam ring). Each ships a `.tscn`.

### `src/world/`
- `ps2_materials.gd` — procedural triplanar stone (flagstone/brick),
  generated in code and applied to every stage CSG at `_ready` by name
  (Wall* -> brick, else flagstone). Since the Modern Stylized Storybook
  Gothic style lock the filter is linear/anisotropic, not nearest.
- `acid_surface.gdshader` — WebGL2-safe animated acid (TIME ripples,
  emission), shared by all acid pools.
- `stages/` — `stage_01_graveyard.tscn` (Stage 1, 7 zones; outdoor
  ground/cliffs are one Blender-built terrain GLB —
  `stage01_terrain.tscn` + `terrain_collision.gd` bakes its trimesh
  collision and vertex-color material),
  `stage_01.gd` (wiring: kill/secret/death/time tracking, ambush and
  lockdown hookup, scorecard, portal), `stage_01_layout.gd` (validator
  data), `greybox_gym.tscn` (movement/combat sandbox).
- `prefabs/` — one scene (+ script where it has behavior) per world
  object: `acid_pool`, `ambush_grave`, `ambush_lockdown` (script-only,
  code-built bars), `bell_switch`, `buried_chest`, `checkpoint_shrine`,
  `crumbling_ledge`, `dead_tree`, `exit_portal`, `gold_grave`,
  `gravestone` (+ `breakable_grave.gd`), `iron_fence`, `moving_platform`,
  `oil_brazier`, `pendulum_axe`, `rolling_bell`, `sealed_gate`,
  `secret_wall`, `stone_pillar`, `trap_floor`.

### `src/audio/`
- `sfx_synth.gd` — every sound effect synthesized in code (zero audio
  files); a file dropped at `assets/audio/<cue>.wav|.ogg` overrides the
  synth version. Also builds the looping procedural ambience.
- `audio_manager.gd` — cue routing, enemy audio hookup (`hook_enemy`),
  low-HP crunch pitch.

### `src/vfx/`
- `combat_vfx.gd` — loot-orb fountains, bone bursts, parry bursts,
  wound sparks, spin-slash rings (`hook_enemy` for spawned enemies).
- `loot_orb.gd` (visual-only pickups), `blob_shadow.gd`,
  `torch_flicker.gd` (OmniLight subclass), `ambient_motes.gd`.

### `src/ui/`
- `hud.gd/.tscn` — signal-driven HUD (armor/shield/throw/spirits/gold,
  boss bar gated on the boss's `show_boss_bar`), gothic panel + the
  legacy debug label tests still read.
- `menu_overlay.gd` — title screen over the live scene + Esc pause;
  skips itself headless / under `input_locked_for_test`.

### `tools/` — dev-only, not gameplay
- `build_input_map.gd` — regenerates the InputMap in `project.godot`
  (NOTE: it truncates everything after the `[input]` section; the
  `[rendering]` section must be re-appended after a run).
- `bot_play.gd` / `bot_diag.gd` — scripted stage driver (weak harness,
  not an oracle), `play_probe.gd` — hands-on play-run driver through
  the real input hooks, `capture_play.gd` — screenshot captures.
- `blender/` — the Stage 1 v2 asset pipeline: `stage01_height.py`
  (shared heightfield: terrain shape + vertex colors + the analytic
  heights the stage rebuild re-seats gameplay nodes with),
  `build_stage01_terrain.py` -> `assets/models/stage01_terrain.glb`
  (6,076 tris), `build_gothic_kit.py` -> `assets/models/props/*.glb`
  (17-piece gothic prop kit). `rebuild_stage01.py` regenerates
  `stage_01_graveyard.tscn` from those assets (delete CSG greybox,
  re-seat 198 gameplay nodes, place kit + micro-beats); it is
  deterministic — re-run it instead of hand-editing generated blocks.

## Core contracts
- `ArmorState.new(start_tier)`; `take_damage()`, `upgrade()`, `hp(cfg)`,
  `speed_multiplier(cfg)`, `spirit_multiplier(cfg)`, `is_dead()`,
  `respawn()`. Pure — emits no signals; the player node wraps it and
  emits `armor_changed`.
- `CombatMath` (static): `shield_after_block`, `shield_after_regen`,
  `throw_charge_after_event`, `can_throw_shield`, `pogo_multiplier`,
  `apply_spirits`, `combo_damage`, `gold_kept_on_death`.
- `MovementMath` (static): `can_jump`, `can_mantle(rise, cfg)`.
- `JumpMetrics` (static): `max_jump_height`, `flat_air_time`,
  `max_gap_distance`, `double_jump_height`.
- `StageValidator` (static): `validate_gap`, `validate_step`,
  `validate_level` — fail-closed: non-positive inputs are failures.
- `StageScore` (static): grade from kills/secrets/deaths fractions.
- Hit convention (uniform): every target implements
  `take_hit(damage, attacker_pos, opts = {})` with
  `opts = {"heavy": bool, "plunge": bool}`; kill credit flows through
  `PlayerCombat.reward_kill(p, e)`.

## Dependency rules
Core never preloads entity/world/UI scripts. Entities may preload core.
UI subscribes to signals only and never mutates player state. Nodes
adapt input/physics and call the core; rules live in `src/core/`.

## Test suites (headless, dependency-free runners)
Run after the one-time `godot --headless --path . --import`:

| Suite | Scope | Checks |
|---|---|---|
| `tests/run_tests.gd` | Pure core: armor, combat math, jump metrics, validator, score | 73 |
| `tests/run_integration.gd` | Real player in the gym: land, run, jump, double jump, lock-on | 10 |
| `tests/run_combat.gd` | Combat in the gym: poise, combo, parry, boomerang, pogo, dodge/spin/air slash, crow rules | 81 |
| `tests/run_art.gd` | Armor set toggling, shield mesh, kit prefabs, grave shattering | 19 |
| `tests/run_stage1.gd` | Stage 1 end-to-end: validator, all 7 zones, ambush/lockdown/trap/secret systems, Warden, scorecard | 123 |
| `tests/run_juice.gd` | Feel layer: hitstop, shake, SFX cue signals, VFX hooks, ambience | 39 |
| **Total at HEAD** | | **345 checks, 0 failures** |

A GDScript runtime error inside a SceneTree suite aborts it silently
(the process idles) — when a suite "hangs", grep its output for
`SCRIPT ERROR` first.

## Web build
Single-threaded WebGL2 export (`variant/thread_support=false`,
`gl_compatibility` renderer) — no COOP/COEP headers needed.
`.github/workflows/pages.yml` rebuilds and deploys
https://kcoaguila-dev.github.io/maximo-like/ on every push to `main`.

## Known exceptions & notes
- `player_controller.gd` (~290 lines) and `enemy_base.gd` (~130) exceed
  the ~120-line target: recorded soft-cap exceptions (input adapter +
  FSM host + combat API in one host node). Splitting is a cleanup item,
  not silently ignored.
- Pushes use a fresh shallow clone + rsync of the working tree (the
  local tree is not itself a git checkout); the remote head and the
  Pages run are verified after every push.
