# CONTROL_DOC — Grimwarden

Non-negotiable invariants. Every change (human or AI) reads this first and runs the tests before reporting done.

## Invariants
1. **Pure core, thin nodes.** Gameplay rules live in `src/core/` as `RefCounted` classes with zero Node/SceneTree dependencies. Nodes only adapt input/physics and call the core.
2. **Signals up, calls down.** Entities emit signals (`armor_changed`, `throw_charges_changed`, `shield_broken`); UI never mutates player state.
3. **Externalized tuning.** No magic numbers in gameplay scripts. Physics, hitstop, armor, shield, and Grim values live in `config/tuning.tres` (`TuningConfig`).
4. **File size cap.** One script per concern, target <= ~120 lines. Split before exceeding.
5. **Greybox first.** No 3D art generation until movement, plunge-bounce, and combat pass playtests on greyboxes (Phase 3 gate).
6. **One phase per approval.** Phases are built and reported separately. An approval for one phase never authorizes the next.
7. **Fair stakes.** Saves/checkpoints are always free. Death never deletes a save. Death = respawn at checkpoint in Silver armor, 50% of unbanked stage gold dropped at a reclaimable grave marker.

## Verification gate (required before any "done" claim)
```bash
godot --headless --path . --import   # once per fresh clone: builds the global class cache
godot --headless --path . --script res://tests/run_tests.gd
```
Must print `ALL TESTS PASSED` and exit 0. Report the exact result; name anything untested.

## Test framework note
Phase 0 uses a dependency-free headless runner (`tests/run_tests.gd`) instead of vendoring GUT, to avoid adding an external addon before Phase 1. The test cases mirror the planned GUT suites (`test_armor_state`, `test_combat_math`, `test_stage_validator`) and can be ported 1:1 if GUT is adopted later — that adoption is a separate, explicit decision.

## Engine note
Design target is Godot 4.5+. Phase 0 code uses only APIs present in Godot 4.3, and is verified headless on 4.3.stable, so it opens forward-compatibly in 4.5+.
