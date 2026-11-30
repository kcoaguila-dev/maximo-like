# GDD — Grimwarden

A stylized PS2-retro 3D action-platformer (*Maximo: Ghosts to Glory* /
*Army of Zin* lineage): a knight whose armor strips away tier by tier
under damage, fighting through compact haunted gauntlets with deliberate
melee, a pogo plunge, and a shield that doubles as a boomerang. Grounded
stakes throughout — there is NO transformation and no invulnerable mode
(Core Identity Pivot, locked 2026-11-29): the hero stays vulnerable and
wins by spacing, timing, and nerve.

## Pillars
1. **Tiered armor & boxers risk-reward:** Gold (3 HP) -> Silver (2 HP) ->
   Ember (1 HP, faster and greedier). Comebacks are fast: spirits
   auto-reforge armor, so a stripped knight is one good fight from
   standing back up.
2. **Kinetic melee:** Every swing steps the knight forward; defense is
   active (dodge-roll i-frames, a 0.20 s parry window), never passive.
3. **Systemic sandbox:** Hazards kill enemies as readily as the player.
   Parried projectiles, domino knockback, and chain-detonating braziers
   make every arena a physics toybox.
4. **Grounded stakes:** Checkpoints and saves are always free. Death =
   respawn at the checkpoint in Silver, 50% of unbanked gold dropped at
   a reclaimable grave marker. Death never deletes a save.
5. **Compact crypt gauntlets:** ~4-minute stages of 30 s combat bowls
   alternating 20 s platforming hazards, ending at an elite gatekeeper.
6. **Modern controls, retro rules:** Full orbit camera + soft lock-on,
   100 ms coyote time, 120 ms jump buffer, ledge-mantle snap, double jump.

## The Armor Loop
| Tier | HP | Identity |
|---|---|---|
| **Gold** | 3 | Sunfire perks: plunge lands with a shockwave (2.4 m, 12 dmg); combo finisher +4 damage and +0.6 range (the "cleave") |
| **Silver** | 2 | The baseline knight — and the tier death respawns you in |
| **Ember** (BOXERS in code) | 1 | Heart boxers: +15% move speed, 2x spirit drops. One hit from death, earning at double rate |

- **Spirits & auto-reforge:** Kills drop spirits. Every **40 spirits**
  immediately reforges one armor tier (overflow carries forward) — no
  menus, no banking decision, the reward lands mid-fight.
- **Relic Graves:** Rare graves (3 in Stage 1, one hidden behind a
  secret wall) grant a permanent armor upgrade when shattered.
- **Gold & graves:** Gold is unbanked until a checkpoint banks it. Death
  drops 50% of unbanked gold as a **Gold Grave** at the death spot;
  walk over it to reclaim. (Known quirk at this commit: a death by
  falling out of the world drops the grave in the void — the fix is
  built and queued with the world-sealing pass, see ROADMAP.)

## Kinetic Combat
- **3-hit combo (10 / 10 / 14)** with 50 ms hitstop. Each swing applies
  a **combo forward-step impulse** (2.5 / 2.8 / 5.2 m/s) and snaps
  toward the lock-on target (else the nearest enemy in the front arc):
  the combo carries the knight through the fight instead of rooting him.
- **Dodge-Roll** (Shift / joypad East): 9.5 m/s for 0.28 s, i-frames for
  the first 0.18 s, 0.45 s cooldown. Buffering an attack mid-roll
  (second half) exits into a **360° Spin-Slash** (14 heavy, 2.6 m radius).
- **Air Slash:** Attack while airborne and rising: 10 damage across the
  front arc, a small upward keep-alive (vy floor 1.5). Once per jump.
  Swings only connect within |dy| <= 2.0 m of the knight — flying
  enemies must be met at their height.
- **Plunge & Pogo Chain:** Attack while falling (or the dedicated
  plunge input) dives at 18 m/s for 20 damage. Bouncing off an enemy
  starts a **pogo chain**: each consecutive bounce multiplies plunge
  damage and spirit rewards by +0.5x, capped at 2.0x, until landing.
  Plunges also shatter graves, ring Bell Switches, and crack
  heavy-only Secret Walls.
- **Guard & Timed Shield Parry:** Hold guard to block frontal hits
  against shield durability (30, regen 5/s after 2 s). Blocking within
  the **0.20 s parry window** is a parry: zero durability loss, 0.08 s
  hitstop, +0.5 throw charge, and every enemy within 3.2 m is staggered
  for 1.2 s.
- **Shield Boomerang:** Melee-charged — +0.5 per kill, +0.5 per plunge
  bounce, max 3 charges. One charge throws the shield: 16 heavy damage,
  14 m/s, 10 m range, then it homes back. It cracks Boneguard shields,
  kills Spitters across acid, rings distant Bell Switches, and only
  damages on the outbound leg.
- **Heavy hits launch:** Any heavy hit (finisher, spin-slash, plunge,
  boomerang, explosions) launches non-boss enemies at 9.0 m/s horizontal
  + 3.5 m/s up — the setup for dominoes and acid kills.

## Systemic Sandbox
- **Universal hazards:** Acid pools and pendulum blades kill non-boss
  enemies instantly (999 heavy) and credit the kill to the player. A
  launched enemy body is itself a weapon (**domino knockback**: 10
  damage + stagger to enemies it touches, 20 heavy to breakables, once
  per target per launch).
- **Parry tennis:** A Grave Spitter orb parried inside the window
  reflects — gold-tinted, gravity-free, aimed at the shooter's body
  center — for 30 heavy damage (it one-shots its own Spitter) and 20
  heavy to breakables. An unparried orb is just blocked.
- **Oil Braziers:** Any hit detonates once: 40 heavy in 3.5 m,
  chain-detonates other braziers, shatters graves, and splashes the
  player for 1 tier inside 2.2 m. Five are placed as arena arguments.
- **Crumbling ledges, trap floors, a rolling bell, pendulum axes** —
  the stage's machinery hurts everything standing in it, impartially.

## Enemy Roster
All enemies telegraph (orange wind-up), flash white on hit, darken with
wounds below 50% HP, and die into a loot fountain. There are no HP bars
on mobs — damage is diegetic.

- **Crypt Skeleton** (35 HP): The dread teacher. Committed-swing
  **poise** — once its wind-up passes 45%, light hits damage but do not
  interrupt (heavy/plunge still do). Strike **lunge** (4.5 m/s) and a
  **flank bias** in its chase make trading blows a losing habit.
- **Shielded Boneguard** (45 HP): Frontal shield blocks light hits;
  heavy hits, plunges, and boomerangs crack it. On guard break the
  shield visibly comes off. Slower, deliberate, the combo's exam.
- **Grave Spitter** (20 HP): Stationary turret lobbing arcing orbs
  (telegraph, travel time, splash). Vulnerable across gaps to the
  boomerang — and to its own parried orb.
- **Belfry Crow** (10 HP): Zero-gravity hover-orbit around its anchor,
  0.55 s telegraphed wind-up, then an 8.5 m/s swoop at the knight's
  locked position. Parrying the swoop swats it dead for free; ground
  swings only reach it within |dy| <= 2.0 m.
- **Ambush Graves:** Graves that rumble (0.35 s) and tip when the
  knight comes within 4.5 m, spawning a live Crypt Skeleton. Six in
  Stage 1, including two guarding the trap-floor pit room.
- **Bell-Tower Warden** (95 HP) — Stage 1's **Elite Gatekeeper**, not a
  spectacle boss: telegraphed slam with a jumpable shockwave ring and a
  double-damage recovery window. He has **no HP bar** (the HUD boss-bar
  hook exists but ships disabled for him): read the fight from wound
  darkening and violet wound-sparks below 50% HP instead.

## Stage 1 — Boneyard Causeway (7 zones, 34 mastery enemies, 8 secrets)
An S-curve climb from a drowned courtyard to a bell-tower summit, with
two loop zones folded off the main path:

1. **Z1 Crypt Gate Courtyard** — spawn, free checkpoint shrine, the
   opening 2-skeleton lesson in poise.
2. **Z2 Sunken Acid Causeway** — stepping stones over acid (a dip costs
   a tier and resets you to the checkpoint), Spitter across the gap.
3. **Z1B Rolling Graveyard Meadow** (loop, NE) — open bowl, mausoleum
   Spitter, chest alcove, three ambush graves.
4. **Z3 Switchback Tomb Terraces** — rising terraces, the High Road
   catwalk, the Sunken Undercroft below, two Bell Switches (one
   boomerang-sniped, one plunge-only) opening the Sealed Gate.
5. **Z4 Belfry Gauntlet** — moving platforms over the drop, crows,
   braziers, a shrine alcove.
6. **Z3B Torchlit Belfry Catacombs** (loop, below Z4) — colonnade hall,
   torch flicker, a side crypt vault, pendulum corridor.
7. **Z5 Bell-Tower Summit** — the Warden under a huge moon. Killing him
   activates the **Exit Portal** behind his perch.

**The 4 surprises:** Ambush Graves that stand up and fight; a **Trap
Floor** in the meadow dropping you into a sunken ambush room; a
**Secret Wall** (heavy/plunge only) hiding the third Relic Grave behind
a leaking gold glow; and the catacomb **Ambush Lockdown** — bars slam
down mid-hall and two waves (2 skeletons, then Boneguard + Spitter)
must die before they rise.

**Mastery scorecard** (`StageScore`, pure core): the clear screen
grades the run — **S**: 100% secrets, >=90% kills, 0 deaths; **A**:
>=75% secrets and kills, <=1 death; **B**: >=50% kills; **C**:
otherwise — with time, kills, secrets, and deaths itemized. Play Again
reloads the stage.

## Tuning defaults
`config/tuning.tres` is authoritative; this table mirrors it verbatim
(field names are the `TuningConfig` export names).

### Movement & camera
| Field | Value | Field | Value |
|---|---|---|---|
| gravity | 22.0 | camera_distance | 6.5 |
| move_speed | 6.0 | camera_pitch_min | -0.95 |
| acceleration | 40.0 | camera_pitch_max | 0.5 |
| jump_velocity | 7.42 | camera_sensitivity | 0.0035 |
| double_jump_scale | 0.85 | lockon_turn_rate | 6.0 |
| coyote_time | 0.10 | air_control | 0.6 |
| jump_buffer | 0.12 | mantle_min_rise | 0.25 |
| plunge_fall_speed | 18.0 | mantle_max_rise | 1.1 |

### Armor, spirits & stakes
| Field | Value | Field | Value |
|---|---|---|---|
| gold_hp | 3 | spirits_per_armor_upgrade | 40 |
| silver_hp | 2 | death_gold_drop_fraction | 0.5 |
| boxers_hp | 1 | hurt_stun_seconds | 0.28 |
| boxers_speed_multiplier | 1.15 | post_hit_invuln_seconds | 0.75 |
| boxers_spirit_multiplier | 2.0 | validator_safety_factor | 0.80 |

### Combat & shield
| Field | Value | Field | Value |
|---|---|---|---|
| combo_damage | [10, 10, 14] | shield_max_durability | 30.0 |
| hitstop_seconds | 0.05 | shield_regen_per_second | 5.0 |
| plunge_damage | 20 | shield_regen_delay | 2.0 |
| plunge_bounce_velocity | 8.0 | throw_max_charges | 3 |
| pogo_chain_step_bonus | 0.5 | throw_charge_per_kill | 0.5 |
| pogo_chain_max_mult | 2.0 | throw_charge_per_bounce | 0.5 |
| gold_plunge_shockwave_radius | 2.4 | throw_damage | 16 |
| gold_plunge_shockwave_damage | 12 | throw_speed | 14.0 |
| gold_finisher_bonus_damage | 4 | throw_max_range | 10.0 |
| gold_finisher_range_bonus | 0.6 | parry_window_seconds | 0.2 |
|  |  | parry_stagger_seconds | 1.2 |

### Kinetic kit & feel
| Field | Value | Field | Value |
|---|---|---|---|
| combo_step_impulses | [2.5, 2.8, 5.2] | sfx_pitch_variance | 0.08 |
| dodge_speed | 9.5 | shake_decay | 4.5 |
| dodge_duration | 0.28 | shake_max_offset | 0.22 |
| dodge_iframes | 0.18 | shake_light | 0.18 |
| dodge_cooldown | 0.45 | shake_medium | 0.38 |
| spin_slash_damage | 14 | shake_heavy | 0.65 |
| spin_slash_radius | 2.6 |  |  |
| air_slash_damage | 10 |  |  |
| heavy_knockback_horizontal | 9.0 |  |  |
| heavy_knockback_upward | 3.5 |  |  |
