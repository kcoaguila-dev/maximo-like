# GDD — Grimwarden (Phase 0 lock)

## Pillars
1. **Tiered armor & boxers risk-reward:** Gold (3 HP, perk: flame cleave) -> Silver (2 HP) -> Heart Boxers (1 HP, +15% move speed, 2x spirit drops).
2. **Deliberate melee + downward plunge:** 3-hit combo (50 ms hitstop on bone impact, cancellable recovery), breakable frontal shield, mid-air plunge that bounces off enemies, shatters graves, and precision-lands.
3. **Grounded stakes (Core Identity Pivot, locked 2026-11-29):** Free checkpoints/saves. There is NO transformation and no invulnerable mode — the hero stays grounded and vulnerable, *Ghosts to Glory* style. Instead, melee charges the **Shield Boomerang** (*Death's Door* style): kills (+0.5) and plunge bounces (+0.5) earn throw charges (max 3); one full charge throws the shield, which flies up to 10 m, cracks Boneguard shields, kills Spitter turrets across acid gaps, and returns. **Pogo-Chain Plunge:** consecutive aerial plunge bounces escalate damage and spirit rewards 1.0x -> 1.5x -> 2.0x until the player lands. The 1-HP armor tier (ArmorState BOXERS) is the **Ember** state in display text: +15% speed, 2x spirits — comebacks are fast because 40 spirits auto-reforge a tier. Death respawns at checkpoint in Silver, dropping 50% unbanked gold at a grave marker.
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
| Throw charges max / per kill / per bounce | 3 / 0.5 / 0.5 |
| Shield throw damage / speed / range | 16 / 14 m/s / 10 m |
| Pogo chain step / cap | +0.5x per bounce / 2.0x |
| Boxers speed / spirit multipliers | 1.15 / 2.0 |
| Stage validator safety factor | 0.80 of max jump reach/height |
