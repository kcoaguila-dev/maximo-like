# GDD — Grimwarden (Phase 0 lock)

## Pillars
1. **Tiered armor & boxers risk-reward:** Gold (3 HP, perk: flame cleave) -> Silver (2 HP) -> Heart Boxers (1 HP, +15% move speed, 2x spirit drops).
2. **Deliberate melee + downward plunge:** 3-hit combo (50 ms hitstop on bone impact, cancellable recovery), breakable frontal shield, mid-air plunge that bounces off enemies, shatters graves, and precision-lands.
3. **Modernized Reaper pact:** Free checkpoints/saves. Grim Gauge fills on melee kills (+18) and plunge bounces (+12); at 100, transform: 10 s invulnerable Reaper with scythe cleaves. Death respawns at checkpoint in Silver, dropping 50% unbanked gold at a grave marker.
4. **Compact crypt gauntlets:** Crypt hub + 3 tight ~4-minute stages + 1 act boss. Rhythm: 30 s combat arenas (2-4 undead) alternating 20 s platforming hazards.
5. **Modern controls, retro rules:** Full orbit camera + soft lock-on, snappy acceleration, 100 ms coyote time, 120 ms jump buffer, ledge-mantle snap.

## Enemies (vertical slice scope, Phases 2/4 — not Phase 0)
Crypt Skeleton, Shielded Boneguard, Grave Spitter, Bell-Tower Warden (mini-boss).

## Tuning defaults (config/tuning.tres is authoritative)
| Value | Default |
|---|---|
| Gravity | 22.0 m/s^2 |
| Move speed (Silver) | 6.0 m/s |
| Jump velocity | 7.42 m/s (~1.25 m max height) |
| Double-jump velocity scale | 0.85 |
| Coyote / jump buffer | 0.10 s / 0.12 s |
| Combo damage | 10 / 10 / 14 |
| Hitstop | 0.05 s |
| Plunge damage / bounce velocity | 20 / 8.0 m/s |
| Shield max durability / regen | 30 / 5 per s after 2 s |
| Grim gauge max / kill / bounce | 100 / 18 / 12 |
| Grim duration | 10 s |
| Boxers speed / spirit multipliers | 1.15 / 2.0 |
| Stage validator safety factor | 0.80 of max jump reach/height |
