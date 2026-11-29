# Grimwarden (maximo-like)

A stylized PS2-retro 3D action-platformer in **Godot 4**, inspired by *Maximo: Ghosts to Glory* and *Maximo vs. Army of Zin* — tiered armor that strips down to heart boxers, a 3-hit sword combo, a downward sword plunge, and a Grim Reaper transformation, with the PS2 friction removed: free saves, full orbit camera, snappy movement.

> **Status: Phase 0 only** — scaffold, design/control docs, externalized tuning, pure testable core logic, and a greybox gym. No gameplay states, enemies, or art yet (Phases 1-4 are separate, gated steps).

## Run the headless core tests

```bash
godot --headless --path . --import   # once per fresh clone: builds the global class cache
godot --headless --path . --script res://tests/run_tests.gd
# Expected: ALL TESTS PASSED, exit code 0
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
