# Grimwarden (maximo-like)

A stylized PS2-retro 3D action-platformer in **Godot 4**, inspired by *Maximo: Ghosts to Glory* and *Maximo vs. Army of Zin* — tiered armor that strips down to heart boxers, a 3-hit sword combo, a downward sword plunge that chains into pogo bounces, and a melee-charged shield boomerang, with the PS2 friction removed: free saves, full orbit camera, snappy movement.

## ▶ Play in your browser

**https://kcoaguila-dev.github.io/maximo-like/** — no install, click and play (single-threaded web build; Chromium or Firefox recommended, gamepad supported). Every push to `main` rebuilds it via GitHub Actions.

> **Status: Stage 1 complete and playable end-to-end** (Phases 0–5 + Kinetic Combat + Systemic Sandbox shipped; see `docs/ROADMAP.md`). Stage 1 *Boneyard Causeway* (`src/world/stages/stage_01_graveyard.tscn`) is a 7-zone S-curve — Crypt Gate Courtyard -> Sunken Acid Causeway -> Rolling Graveyard Meadow (loop) -> Switchback Tomb Terraces -> Belfry Gauntlet -> Torchlit Belfry Catacombs (loop) -> Bell-Tower Summit — with 34 mastery enemies (Crypt Skeletons with committed-swing poise, Shielded Boneguards, Grave Spitters, Belfry Crows), 8 secrets, ambush graves, a trap floor, a secret wall, a catacomb lockdown, and the Bell-Tower Warden as elite gatekeeper (no HP bar — read his wounds). Killing the Warden opens the Exit Portal and grades the run S/A/B/C on the mastery scorecard. Layout gaps/steps are asserted against the jump validator from `stage_01_layout.gd`; the full gate is 315 headless checks, 0 failures.

## Play Stage 1

Stage 1 is the main scene: open `project.godot` in Godot and press Play, or run `godot --path .` (the greybox gym sandbox is at `src/world/stages/greybox_gym.tscn`).
Controls (InputMap actions in project.godot, regenerate via tools/build_input_map.gd): WASD/arrows or left stick move, mouse orbit (click to capture) or right stick, Space / joypad South jump & double jump, Left-click / J / joypad West attack (attack while rising = air slash; attack while falling plunges — no backward hold; dedicated plunge: C / Q / joypad North), **Shift / joypad East dodge-roll** (buffer an attack mid-roll for a 360° spin-slash), Right-click / K / joypad L1 guard (block within 0.20 s of impact to parry), L / E / joypad R1 shield throw (1 charge; earn ½ per kill or plunge bounce, max 3), Tab / middle-click / joypad R3 lock-on, **Esc pause** (title screen: click to play).

## Run the headless core tests

```bash
godot --headless --path . --import   # once per fresh clone: builds the global class cache
godot --headless --path . --script res://tests/run_tests.gd
# Expected: ALL TESTS PASSED, exit code 0
godot --headless --path . --script res://tests/run_integration.gd
# Expected: INTEGRATION PASSED, exit code 0 (real player in the gym: land, run, jump, double jump, lock-on)
godot --headless --path . --script res://tests/run_combat.gd
# Expected: COMBAT PASSED (combo kill + rewards, shield block, armor strip, plunge vs boneguard, shield boomerang, pogo chains)
godot --headless --path . --script res://tests/run_art.gd
# Expected: ART PASSED (armor set toggling, shield mesh, kit prefabs, grave shattering)
godot --headless --path . --script res://tests/run_stage1.gd
# Expected: STAGE1 PASSED (validator, shrine, spitter, crumbling ledges, acid, Warden slam/recovery/clear)
godot --headless --path . --script res://tests/run_juice.gd
# Expected: JUICE PASSED (hitstop, camera shake, SFX cues, VFX hooks, ambience)
# Full gate at HEAD: 315 checks, 0 failures across all 6 suites
```

## Open the greybox gym

Open `project.godot` in Godot 4.3+ (design target 4.5+) and run the main scene, or:

```bash
godot --path .   # main scene is src/world/stages/greybox_gym.tscn
```

## Layout

- `docs/` — GDD, ARCHITECTURE, ROADMAP, ART_PIPELINE, and the non-negotiable CONTROL_DOC every change is gated on
- `config/tuning.tres` — single source of truth for physics/combat numbers (no magic numbers in scripts)
- `src/core/` — pure `RefCounted` logic, zero SceneTree deps: armor, combat/movement/camera math, jump metrics, stage validator, mastery score
- `src/entities/` — player (controller, combat, FSM states, camera rig, shield boomerang) and enemies (base brain + skeleton, boneguard, spitter, crow, warden)
- `src/world/` — Stage 1 (7 zones) + greybox gym, ~20 prefabs, procedural PS2 materials, acid shader
- `src/audio/` + `src/vfx/` + `src/ui/` — synthesized SFX/ambience, combat VFX, signal-driven HUD and menu
- `tests/` — 6 dependency-free headless suites, 315 checks (see CONTROL_DOC on why GUT is not vendored yet)
