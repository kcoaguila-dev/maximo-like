# Debugging Grimwarden — Debug Mode & the AI playbook

One name for all of it: **Debug Mode**. Two halves:

- **In-game Debug Mode** (for the human): the `DebugOverlay`
  autoload (`src/debug/debug_overlay.gd`) hosts the full panel
  (`src/debug/debug_panel.gd`, fly controller
  `src/debug/debug_fly.gd`, log bookkeeping
  `src/debug/debug_cue_log.gd`). Built 2026-12-01. The panel is
  created lazily the first time dev mode turns on — in normal
  play nothing is built, nothing processes, nothing captures
  input. Gating:
  - `?dev=1` in the page URL or `--dev` on the command line:
    dev mode on at startup (FPS readout + panel).
  - `?fps=1` / `--fps`: FPS readout only; the panel is never
    built, and F9 there only toggles the readout.
  - **F9**: from an off state, turns dev mode on; in dev mode,
    turns everything off. Turning dev mode on frees the mouse
    (the panel is clickable; buttons are also keyboard-focusable
    via Tab + Enter).
  Panel controls (top-right):
  - **Fly / Noclip** (checkbox): the knight flies — collision
    layer/mask zeroed, the input poll locked so the FSM never
    fires jumps/attacks mid-flight, movement steered by the
    normal move input relative to the camera at 3x move speed,
    **Jump** rises and **Dodge** sinks. Unchecking restores
    collision + input, zeroes velocity, and the knight falls and
    lands normally: a landing grace keeps resetting the
    fall-peak tracker until he is grounded, so the lethal-fall
    rule measures the fall from where flight ended, never from
    the flight's height. Implemented entirely through the
    player's public state; no player script is edited.
  - **Pause** (checkbox): pauses the tree. The overlay runs
    `PROCESS_MODE_ALWAYS`, so the panel stays responsive and
    can unpause. (It will also release a pause a game menu set —
    it is a dev tool, not a menu citizen.)
  - **Time scale** buttons: x0.25 / x0.5 / x1 / x2 set
    `Engine.time_scale`.
  - **Spawner**: one button per enemy kind — Skeleton,
    Boneguard, Spitter, Crow, Crypt Captain, Bell Tower
    Warden — spawning a live, normally-behaving enemy 4 m in
    front of the knight (0.5 m up, so slope seating settles it).
  - **Readouts**: player position, velocity (+speed), grounded,
    FSM state, fly on/off; the nearest enemy's kind, derived
    state (dead / windup / staggered / active), distance, and
    HP. (No zone readout: zone membership is not derivable from
    the player's position cheaply, so it is omitted rather than
    faked.)
  - **Cue log**: the last 8 log lines — every audio cue the
    AudioManager tried to play (mirrored from its `cue_log` by
    snapshot diff, so capped-log wraparound is handled) plus
    player events: hit landed (heavy/plunge noted), parry,
    shield blocked / BROKEN, plunge bounce, player died, gate
    key acquired; panel actions (spawn / fly / pause /
    time-scale) log themselves too. Bell and enemy signals are
    not hooked individually — their audible side already lands
    in the cue stream.
  Verified by `tools/probe_debug_panel_tmp.gd` (throwaway,
  deleted after verification): dev gating via `--dev`, noclip
  layer/mask zeroing, a 9.35 m rise in 30 physics frames of
  Jump, one spawn of each of the six kinds into the `enemies`
  group, time_scale 0.25 set/restore, tree pause/unpause, and
  the fly-off restore + live landing. The cue-log snapshot diff
  is unit-checked in `tests/run_tests.gd`. Not yet built from
  the original spec list: frame-step, attack-range sector
  display, collision-shape display, per-enemy floating labels,
  god mode.
- **FPS readout**: the `DebugOverlay` autoload
  (`src/debug/debug_overlay.gd`) shows FPS / frame ms / draw
  calls / primitives when enabled by `?fps=1` or `?dev=1` in the
  page URL, `--fps` / `--dev` on the command line, or the F9 key.
  This is how frame rate gets measured on a real device GPU (a
  phone browser), where no external profiler can reach.
- **AI inspection** (for Muse): the headless harness below, plus
  the **Godot MCP bridge** (godot-mcp-runtime, adopted 2026-12-01 —
  see CONTROL_DOC.md). The MCP session is the live half: it boots
  the real game (Godot 4.5, Xvfb/OpenGL3), reads live state with
  `run_script`, drives input, screenshots, and streams the game's
  own error output back as an oracle. Client and rules:
  `~/workspace/custom-connectors/custom.godot-mcp/CONNECTOR.md`.
  The headless harness remains the deterministic half. Both
  follow the pattern the MCP servers and LLM playtesting research
  converge on: structured state over pixels, deterministic
  stepping, scenario setup through the game's own hooks, and a
  feedback record after every action.

## The AI inspector

```
godot --headless --path . --script res://tools/ai_inspect.gd -- --scene stage
godot --headless --path . --script res://tools/ai_inspect.gd -- --scene gym --fight
```

Writes `ai_reports/inspect_<scene>.json` and echoes a compact
summary. The report carries: player position/velocity, armor tier,
lives/gold/spirits, FSM state, i-frame timers; per-enemy scene,
position, distance to player, HP, windup + windup progress,
cooldown, stagger, attack range/variant, whether it holds a
CombatDirector attack token, and its current animation clip; the
AudioManager cue-log tail. `--fight` drives the knight at the
nearest enemy through the real input hooks (`set_move`,
`do_attack_press`) and traces the enemy's attack cycle — windup
start (clip + cues at that moment), every `struck`, and the
resulting armor-tier change. That trace is the machine-checkable
answer to "did it animate / did it make a sound / from how far
can it hit me".

## The rest of the harness (already in the repo)

- **Suites** (`tests/run_*.gd`): the 6-suite gate; run after every
  change, 0 failures or it isn't done.
- **Captures** (`tools/capture_*.gd` under `xvfb-run` + opengl3):
  rendered screenshots for anything visual — headless state can
  prove logic, never looks.
- **Play runs** (`tools/play_run.gd`): scripted-hands playthrough
  through the real input hooks, no teleports.
- **Cue log**: `AudioManager.cue_log` / `last_cue` record every cue
  the game *tried* to play. Headless audio is a dummy driver, so
  cues are verified as signals/streams — actual audibility still
  needs human ears.

## Rules that keep the AI honest

- Reproduce first, fix second; a claim needs a probe, a suite
  line, or a screenshot behind it.
- Read optional state via `get()` / `get_node_or_null` — a null
  method call in a headless SceneTree script hangs the run
  instead of failing it.
- Unmeasurable values come back as missing/null in the report,
  never invented.
- Debug tooling never ships in the player's way: the in-game
  overlay is opt-in, and the inspector is a `tools/` script, not
  part of the exported game.
