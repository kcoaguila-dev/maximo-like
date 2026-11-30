# ROADMAP — Grimwarden

Where the project stands and what comes next. Detail lives in the GDD
(gameplay), ARCHITECTURE (code), and ART_PIPELINE (asset production);
this file is the checklist a new session should orient by.

## Completed
- [x] **Phase 0** — Pure core (armor, combat math, jump metrics,
      fail-closed stage validator), tuning resource, greybox gym,
      dependency-free headless test runner
- [x] **Phase 1** — Player controller + FSM (locomotion, aerial, mantle,
      double jump), orbit camera rig, soft lock-on
- [x] **Phase 2** — Melee combo, plunge + pogo bounce, shield guard,
      breakable graves, checkpoint shrines (free saves, fair stakes)
- [x] **Phase 3** — Greybox playtest gate + PS2 art kit (procedural
      stone, blob shadows, kit prefabs)
- [x] **Phase 4** — Enemy roster v1 (Crypt Skeleton, Shielded
      Boneguard, Grave Spitter) + Bell-Tower Warden mini-boss
- [x] **Phase 5** — Game feel: synthesized SFX, camera trauma shake,
      combat VFX, hitstop
- [x] **Core Identity Pivot** — Grim Mode removed; Shield Boomerang +
      Pogo-Chain Plunge + Ember display tier locked in its place
- [x] **Stage 1, 5 zones** — S-curve courtyard -> acid causeway ->
      terraces -> gauntlet -> summit, Warden clear condition
- [x] **Content Variety & Mastery** — Bell Switches + Sealed Gate,
      buried chests, moving platforms, Exit Portal, S/A/B/C scorecard
- [x] **Living Game polish** — Loot fountains, procedural ambience,
      lock-on reticle, hit-flash, menu overlay, ambient motes
- [x] **Combat Dread pass** — Committed-swing poise, strike lunge,
      flank bias, diegetic wound damage, High Road + Undercroft
- [x] **Approach A** — Timed Shield Parry (0.20 s), Ambush Graves,
      Stage 1 grows to **7 zones** (Rolling Graveyard Meadow +
      Torchlit Belfry Catacombs loops)
- [x] **Kinetic Combat** — Combo forward-step, Dodge-Roll + Spin-Slash,
      Air Slash, heavy launches, acid credited kills
- [x] **Systemic Sandbox** — Pendulum/domino kills, parry tennis, Oil
      Braziers, Secret Wall + relic nook, Trap Floor, Rolling Bell,
      catacomb Ambush Lockdown
- [x] **Belfry Crow + Gatekeeper reframe** — 4th enemy archetype;
      Warden at 95 HP with diegetic tells and no HP bar
- [x] **World-hole fix** — Courtyard NE seam floored; fall-out-of-world
      is a death + checkpoint respawn (y < -20 failsafe)
- [x] **WebGL Pages deploy** — Single-threaded web build, live at
      https://kcoaguila-dev.github.io/maximo-like/, rebuilt by GitHub
      Actions on every push to `main`
- [x] **Verification at HEAD** — 345 headless checks, 0 failures,
      across 6 suites (see ARCHITECTURE)

## Next steps
- [x] **World-Sealing & Wide-Linear Perimeter Polish** — Perimeter
      walls grouped + invisible blockers, mantle seal, continuous
      swamp basin under the stage (replaces the black void),
      always-recoverable gold grave (last-safe-ground anchor), haunted
      valley horizon skirt; mixed cliff / vista-fence / archway
      perimeters and off-axis decor so the stage reads as a place
- [x] **Visual & Camera Overhaul** — Dark murky valley basin (acid
      shader only in the Z2 pools), sightline cliff ridges masking
      Zones 4/5, heroic camera (5.3 distance, 1.5 pivot, -0.16 pitch,
      gentle auto-align), soft-seam flagstone/brick, grass-dominant
      outdoors, GoldGrave rune ring replacing the 4 m debug beacon,
      tapered dead trees, grass embankment ramps
- [x] **Graveyard Sandbox Overhaul** — 5-material biome palette
      (grass/cobble/cliff/crypt/timber) routed by name prefix, valley
      height-mist fog, 12 one-hit BreakableProps (crate/urn/coffin)
      bursting physical LootOrb fountains, BuriedChest plunge fountain,
      2 tease overlook mounds with loot on top
- [ ] **Phase 6A/6B/6C — 3D Art Swap** (see ART_PIPELINE) — 2D orthos
      -> Meshy/Tripo generation -> Blender cleanup -> AccuRig/Mixamo
      rigging and animation, greybox -> final meshes in stages
- [ ] **Real SFX/BGM** — Recorded/mastered audio dropped into
      `res://assets/audio/` (files there already override the
      synthesized cues by name; BGM loops join the ambience)
- [ ] **Stage 1-2 / 1-3** — Two more stages on the Stage 1 systems
      (new zone themes, same validator + mastery rules)
- [ ] **Act 1 Boss** — A true spectacle boss above the Warden's
      gatekeeper tier (the HUD boss-bar hook ships ready for it)

## Standing rules for any new work
- Read `docs/CONTROL_DOC.md` first; its invariants are non-negotiable.
- One phase per approval; a pasted brief is not blanket scope.
- Run all 6 headless suites before claiming done; report exact counts
  and name anything untested (feel is verified by a human playtest on
  the live Pages build, never by the bot).
