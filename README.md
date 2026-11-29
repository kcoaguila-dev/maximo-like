# Grimwarden (maximo-like)

A stylized PS2-retro 3D action-platformer in **Godot 4**, inspired by *Maximo: Ghosts to Glory* and *Maximo vs. Army of Zin* — tiered armor that strips down to heart boxers, a 3-hit sword combo, a downward sword plunge that chains into pogo bounces, and a melee-charged shield boomerang, with the PS2 friction removed: free saves, full orbit camera, snappy movement.

## ▶ Play in your browser

**https://kcoaguila-dev.github.io/maximo-like/** — no install, click and play (single-threaded web build; Chromium or Firefox recommended, gamepad supported). Every push to `main` rebuilds it via GitHub Actions.

> **Status: Phase 5 — vertical slice + game feel (procedural SFX, camera shake, combat VFX) complete.** Stage 1 *Boneyard Causeway* (`src/world/stages/stage_01_graveyard.tscn`): crypt hub start with a free checkpoint shrine, 3 combat arenas (skeletons, Shielded Boneguard, Grave Spitter turrets), 2 platforming gauntlets (crumbling ledges and static platforms over acid, a pendulum axe), breakable graves, a second shrine before the boss, and the Bell-Tower Warden mini-boss (telegraphed slam, jumpable shockwave ring, double-damage recovery window). Killing the Warden clears the stage. Layout gaps/steps are asserted against the jump validator from `stage_01_layout.gd`.

## Play Stage 1

Stage 1 is the main scene: open `project.godot` in Godot and press Play, or run `godot --path .` (the greybox gym sandbox is at `src/world/stages/greybox_gym.tscn`).
Controls (InputMap actions in project.godot, regenerate via tools/build_input_map.gd): WASD/arrows or left stick move, mouse orbit (click to capture) or right stick, Space / joypad South jump & double jump, Left-click / J / joypad West attack (attack while airborne and falling plunges — no backward hold; dedicated plunge: C / Q / joypad North), Right-click / K / joypad L1 guard, L / E / joypad R1 shield throw (1 charge; earn ½ per kill or plunge bounce, max 3), Tab / middle-click / joypad R3 lock-on.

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
```

## Open the greybox gym

Open `project.godot` in Godot 4.3+ (design target 4.5+) and run the main scene, or:

```bash
godot --path .   # main scene is src/world/stages/greybox_gym.tscn
```

## Layout

- `docs/` — GDD, architecture, and the non-negotiable CONTROL_DOC every change is gated on
- `config/tuning.tres` — single source of truth for physics/combat numbers (no magic numbers in scripts)
- `src/core/` — pure `RefCounted` logic, zero SceneTree deps: armor, combat math, jump metrics, stage validator
- `src/world/stages/greybox_gym.tscn` — bare-box movement gym (platforms placed within validator limits)
- `tests/run_tests.gd` — dependency-free headless test runner (see CONTROL_DOC on why GUT is not vendored yet)
